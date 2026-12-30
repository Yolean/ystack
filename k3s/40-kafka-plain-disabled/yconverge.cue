package kafka_plain_disabled

import (
	"yolean.se/ystack/yconverge/verify"
	"yolean.se/ystack/k3s/02-namespace-kafka:namespace_kafka"
)

_dep_ns: namespace_kafka.step

step: verify.#Step & {
	checks: [
		{
			kind:      "rollout"
			resource:  "statefulset/kafka"
			namespace: "kafka"
			timeout:   "180s"
		},
		{
			kind:        "exec"
			command:     "y-cluster-kafka --context=$CONTEXT run kafka-metadata-quorum.sh describe --status"
			timeout:     "120s"
			description: "kafka quorum has a leader"
		},
	]
}
