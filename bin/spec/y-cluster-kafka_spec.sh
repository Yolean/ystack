# y-cluster-kafka's choices of image, container and bootstrap, with a stub kubectl.
# The stub answers the StatefulSet read by evaluating the script's own jsonpath with
# the real kubectl against a local manifest (annotate --local needs no cluster),
# and prints the args of kubectl run instead of starting a pod.

Describe 'y-cluster-kafka'

  setup() {
    REAL_KUBECTL=$(command -v kubectl) || { echo "kubectl is required on PATH" >&2; return 1; }
    STUB_DIR=$(mktemp -d "$SHELLSPEC_TMPBASE/y-cluster-kafka.XXXXXX")
    cat > "$STUB_DIR/kubectl" <<EOF
#!/bin/sh
case " \$* " in
  *" get service y-bootstrap "*) [ -f "$STUB_DIR/y-bootstrap" ] ;;
  *" get statefulset kafka "*)
    for jsonpath in "\$@"; do :; done # the last arg, -o's value
    KUBECONFIG=/dev/null exec "$REAL_KUBECTL" annotate --local -f "$STUB_DIR/statefulset.yaml" stub=1 -o "\$jsonpath" ;;
  *" run "*) printf '%s\n' "\$@" ;;
  *) echo "stub kubectl: unexpected call: \$*" >&2; exit 99 ;;
esac
EOF
    chmod +x "$STUB_DIR/kubectl"
    # run command looks names up in PATH, also ./name, so this bin/ comes first
    export PATH="$STUB_DIR:$SHELLSPEC_PROJECT_ROOT:$PATH"
  }
  BeforeEach 'setup'

  # statefulset NAME=IMAGE... writes the kafka StatefulSet's containers, in order
  statefulset() {
    {
      printf '%s\n' 'apiVersion: apps/v1' 'kind: StatefulSet' 'metadata:' '  name: kafka' \
        'spec:' '  template:' '    spec:' '      containers:'
      for c in "$@"; do
        printf '      - name: %s\n        image: %s\n' "${c%%=*}" "${c#*=}"
      done
    } > "$STUB_DIR/statefulset.yaml"
  }

  with_y_bootstrap() {
    touch "$STUB_DIR/y-bootstrap"
  }

  It 'requires --context'
    When run command y-cluster-kafka topic list
    The status should eq 1
    The error should include 'ERROR: --context is required'
  End

  Describe 'ystack brokers: kafka-native in container kafka'

    It 'runs the JVM image of the same tag without the digest, at y-bootstrap'
      statefulset kafka=apache/kafka-native:4.4.0@sha256:0000000000000000000000000000000000000000000000000000000000000000
      with_y_bootstrap
      When run command y-cluster-kafka --context=test topic list
      The status should eq 0
      The output should include '--image=apache/kafka:4.4.0'
      The output should not include 'sha256'
      The output should include '--attach'
      The output should include 'y-bootstrap.kafka.svc.cluster.local:9092'
      The output should include '/opt/kafka/bin/kafka-topics.sh'
    End

    It 'keeps the registry of a mirror, also one with a port'
      statefulset kafka=registry.example:5000/mirror/kafka-native:4.4.0@sha256:0000000000000000000000000000000000000000000000000000000000000000
      with_y_bootstrap
      When run command y-cluster-kafka --context=test topic list
      The status should eq 0
      The output should include '--image=registry.example:5000/mirror/kafka:4.4.0'
    End

    It 'maps an image without a registry or digest'
      statefulset kafka=kafka-native:4.4.0
      with_y_bootstrap
      When run command y-cluster-kafka --context=test topic list
      The status should eq 0
      The output should include '--image=kafka:4.4.0'
    End

  End

  Describe 'JVM brokers in container broker, after a sidecar'

    It 'runs the broker image as it is, digest included, at bootstrap where there is no y-bootstrap'
      statefulset metrics=registry.example/exporter:1.0 broker=apache/kafka:4.4.0@sha256:1111111111111111111111111111111111111111111111111111111111111111
      When run command y-cluster-kafka --context=test topic list
      The status should eq 0
      The output should include '--image=apache/kafka:4.4.0@sha256:1111111111111111111111111111111111111111111111111111111111111111'
      The output should include '--bootstrap-server
bootstrap.kafka.svc.cluster.local:9092'
    End

    It 'accepts an image pinned by digest alone'
      statefulset metrics=registry.example/exporter:1.0 broker=registry.example/apache/kafka@sha256:1111111111111111111111111111111111111111111111111111111111111111
      When run command y-cluster-kafka --context=test topic list
      The status should eq 0
      The output should include '--image=registry.example/apache/kafka@sha256:1111111111111111111111111111111111111111111111111111111111111111'
    End

  End

  It 'refuses an image that is not apache/kafka or kafka-native'
    statefulset kafka=redpandadata/redpanda:v24.1.1
    When run command y-cluster-kafka --context=test topic list
    The status should eq 1
    The error should include "expected a kafka or kafka-native image in statefulset kafka, got 'redpandadata/redpanda:v24.1.1'"
    The output should eq ''
  End

  It 'refuses a StatefulSet without a container kafka or broker'
    statefulset metrics=apache/kafka:4.4.0
    When run command y-cluster-kafka --context=test topic list
    The status should eq 1
    The error should include "got ''"
  End

  Describe 'subcommands'

    It 'passes run args after --bootstrap-server'
      statefulset broker=apache/kafka:4.4.0
      When run command y-cluster-kafka --context=test run kafka-metadata-quorum.sh describe --status
      The status should eq 0
      The output should include '/opt/kafka/bin/kafka-metadata-quorum.sh
--bootstrap-server
bootstrap.kafka.svc.cluster.local:9092
describe
--status'
    End

    It 'produces with stdin attached'
      statefulset broker=apache/kafka:4.4.0
      When run command y-cluster-kafka --context=test topic produce t1
      The status should eq 0
      The output should include '--stdin'
      The output should not include '--attach'
      The output should include '/opt/kafka/bin/kafka-console-producer.sh'
      The output should include '--topic
t1'
    End

    It 'consumes from the beginning with extra flags'
      statefulset broker=apache/kafka:4.4.0
      When run command y-cluster-kafka --context=test topic consume t1 --max-messages 1
      The status should eq 0
      The output should include '--topic
t1
--from-beginning
--max-messages
1'
    End

  End

End
