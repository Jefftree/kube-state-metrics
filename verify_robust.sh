#!/bin/bash
set -e

KUBECONFIG=/var/run/kubernetes/admin.kubeconfig
KSM_BIN=./kube-state-metrics
PORT_0=8081
PORT_1=8083

echo "Ensuring pods exist..."
# Ensure we have enough pods
TOTAL_PODS_CLUSTER=$(kubectl --kubeconfig $KUBECONFIG get pods -A --no-headers | wc -l)
echo "Cluster total pods (kubectl): $TOTAL_PODS_CLUSTER"

# Start Shard 0
echo "Starting KSM Shard 0/2..."
$KSM_BIN --kubeconfig $KUBECONFIG --total-shards 2 --shard 0 --port $PORT_0 --telemetry-port 8082 --resources pods > ksm_0.log 2>&1 &
PID_0=$!

# Start Shard 1
echo "Starting KSM Shard 1/2..."
$KSM_BIN --kubeconfig $KUBECONFIG --total-shards 2 --shard 1 --port $PORT_1 --telemetry-port 8084 --resources pods > ksm_1.log 2>&1 &
PID_1=$!

echo "Waiting for KSM to scrape (15s)..."
sleep 15

# Fetch metrics and extract pod UIDs or names
# kube_pod_info{namespace="...",pod="...",uid="..."}
# We'll extract unique (namespace, pod) pairs.

curl -s localhost:$PORT_0/metrics | grep "kube_pod_info{" > shard_0_metrics.txt
curl -s localhost:$PORT_1/metrics | grep "kube_pod_info{" > shard_1_metrics.txt

# Parse pods
# key: namespace/pod
get_pods() {
    cat $1 | sed -n 's/.*namespace="\([^"]*\)",pod="\([^"]*\)".*/\1\/\2/p' | sort
}

get_pods shard_0_metrics.txt > shard_0_pods.txt
get_pods shard_1_metrics.txt > shard_1_pods.txt

COUNT_0=$(wc -l < shard_0_pods.txt)
COUNT_1=$(wc -l < shard_1_pods.txt)

echo "Shard 0 count: $COUNT_0"
echo "Shard 1 count: $COUNT_1"

# Check for duplicates
comm -12 shard_0_pods.txt shard_1_pods.txt > duplicates.txt
DUP_COUNT=$(wc -l < duplicates.txt)

echo "Duplicates count: $DUP_COUNT"

# Cleanup
kill $PID_0 $PID_1
echo "KSM instances killed."

SUM=$((COUNT_0 + COUNT_1))
echo "Total KSM pods: $SUM"

if [ "$DUP_COUNT" -ne 0 ]; then
    echo "FAILURE: Found duplicates!"
    cat duplicates.txt
    exit 1
fi

if [ "$SUM" -eq "$TOTAL_PODS_CLUSTER" ]; then
    echo "SUCCESS: Pod counts match and no duplicates!"
else
    echo "WARNING: Sum ($SUM) != Cluster Total ($TOTAL_PODS_CLUSTER). Maybe some pods failed to list or new pods appeared."
    # List missing or extra
    cat shard_0_pods.txt shard_1_pods.txt | sort > ksm_all_pods.txt
    kubectl --kubeconfig $KUBECONFIG get pods -A --no-headers | awk '{print $1"/"$2}' | sort > cluster_pods.txt
    
    echo "Missing in KSM:"
    comm -23 cluster_pods.txt ksm_all_pods.txt
    
    echo "Extra in KSM:"
    comm -13 cluster_pods.txt ksm_all_pods.txt
fi
