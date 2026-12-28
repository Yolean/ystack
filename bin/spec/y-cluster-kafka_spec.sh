# y-cluster-kafka's args to kubectl, with a stub that prints them, one per line.

Describe 'y-cluster-kafka'

  setup() {
    STUB_DIR=$(mktemp -d "$SHELLSPEC_TMPBASE/y-cluster-kafka.XXXXXX")
    printf '%s\n' '#!/bin/sh' "printf '%s\\n' \"\$@\"" > "$STUB_DIR/kubectl"
    chmod +x "$STUB_DIR/kubectl"
    # run command looks names up in PATH, also ./name, so this bin/ comes first
    export PATH="$STUB_DIR:$SHELLSPEC_PROJECT_ROOT:$PATH"
  }
  BeforeEach 'setup'

  It 'requires --context'
    When run command y-cluster-kafka topic list
    The status should eq 1
    The error should include 'ERROR: --context is required'
  End

  It 'runs the tool beside the broker, over INTERNAL with the broker certificate'
    When run command y-cluster-kafka --context=test topic list
    The status should eq 0
    The output should include '--context=test
-n
kafka
exec
kafka-0
-c
tls-reload'
    The output should include ':9091" --command-config /etc/kafka/internal-client.properties'
    The output should include 'kafka-topics.sh
--list'
  End

  It 'passes run args to the script'
    When run command y-cluster-kafka --context=test run kafka-metadata-quorum.sh describe --status
    The status should eq 0
    The output should include 'kafka-metadata-quorum.sh
describe
--status'
  End

  It 'produces with stdin attached'
    When run command y-cluster-kafka --context=test topic produce t1
    The status should eq 0
    The output should include 'exec
--stdin
kafka-0'
    The output should include 'kafka-console-producer.sh
--topic
t1'
  End

  It 'consumes from the beginning with extra flags'
    When run command y-cluster-kafka --context=test topic consume t1 --max-messages 1
    The status should eq 0
    The output should not include '--stdin'
    The output should include '--topic
t1
--from-beginning
--max-messages
1'
  End

End
