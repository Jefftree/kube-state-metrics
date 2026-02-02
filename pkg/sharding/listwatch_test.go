/*
Copyright 2019 The Kubernetes Authors All rights reserved.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

package sharding

import (
	"testing"

	v1 "k8s.io/api/core/v1"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/apimachinery/pkg/types"
)

func TestSharding(t *testing.T) {
	cm := &v1.ConfigMap{
		ObjectMeta: metav1.ObjectMeta{
			Name:      "configmap1",
			Namespace: "ns1",
			UID:       types.UID("test_uid"),
		},
	}

	start1, end1 := CalculateShardRange(0, 2)
	s1 := &sharding{
		shard:       0,
		totalShards: 2,
		start:       start1,
		end:         end1,
	}
	start2, end2 := CalculateShardRange(1, 2)
	s2 := &sharding{
		shard:       1,
		totalShards: 2,
		start:       start2,
		end:         end2,
	}

	keep1 := s1.keep(cm)
	keep2 := s2.keep(cm)

	if keep1 == keep2 {
		t.Fatalf("Object must belong to exactly one shard (shard 1: %v, shard 2: %v)", keep1, keep2)
	}
}
