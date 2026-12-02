#!/bin/bash
# Runs in the JVM image, as an init container: the native image's own
# setup formats storage for a static quorum only.
# https://issues.apache.org/jira/browse/KAFKA-21277 (fix version 4.5.0) adds
# STORAGE_FORMAT_ARGS to the image's setup. From 4.5.0 this script can instead
# run in the native container: set STORAGE_FORMAT_ARGS per ordinal, then exec
# /etc/kafka/docker/run, and the JVM image leaves the broker pod.
set -euo pipefail

: "${CLUSTER_ID:?}"
: "${HEADLESS_DOMAIN:?}"
CONFIG_DIR=${CONFIG_DIR:-/etc/kafka/generated}
DATA_DIR=${DATA_DIR:-/var/lib/kafka/data/logs}

ORDINAL=${HOSTNAME##*-}
STATEFULSET=${HOSTNAME%-*}
case "$ORDINAL" in
  ''|*[!0-9]*) echo "Expected a StatefulSet pod name, got $HOSTNAME" >&2; exit 1 ;;
esac

cp /etc/kafka/template/server.properties "$CONFIG_DIR/server.properties"
cat >> "$CONFIG_DIR/server.properties" <<PROPS

node.id=$ORDINAL
advertised.listeners=PLAINTEXT://$HOSTNAME.$HEADLESS_DOMAIN:9092,CONTROLLER://$HOSTNAME.$HEADLESS_DOMAIN:9093
controller.quorum.bootstrap.servers=$STATEFULSET-0.$HEADLESS_DOMAIN:9093
PROPS

if [ -f "$DATA_DIR/meta.properties" ]; then
  echo "$DATA_DIR is formatted"
  exit 0
fi

# Pod 0 starts the quorum as its only voter. Every other pod starts as
# an observer and, with controller.quorum.auto.join.enable, adds itself.
# Pod 0 must therefore never be re-formatted while other pods have data.
if [ "$ORDINAL" = 0 ]; then
  QUORUM=--standalone
else
  QUORUM=--no-initial-controllers
fi
/opt/kafka/bin/kafka-storage.sh format --cluster-id "$CLUSTER_ID" $QUORUM \
  --config "$CONFIG_DIR/server.properties"
