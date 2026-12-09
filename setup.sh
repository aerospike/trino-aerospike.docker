#!/bin/bash
set -e

# trinodb/trino:484 has no gettext, so envsubst is not available and cannot
# be installed. Replace ${VAR} from the current environment using bash only.
# Unset variables expand to an empty string, which is what envsubst did.
render_template() {
    local src=$1
    local dest=$2
    local data result="" after name value

    # Command substitution drops trailing newlines. Append a sentinel so the
    # rendered file keeps the template's exact ending.
    data=$(cat "$src"; printf x)
    data=${data%x}

    while [[ -n $data ]]; do
        if [[ $data == \$\{[A-Za-z_]* ]]; then
            after=${data:2}
            name=${after%%\}*}
            if [[ $name =~ ^[A-Za-z_][A-Za-z0-9_]*$ && $after == *\}* ]]; then
                value=${!name-}
                result+=$value
                data=${after#*\}}
                continue
            fi
        fi
        result+=${data:0:1}
        data=${data:1}
    done
    printf '%s' "$result" > "$dest"
}

AEROSPIKE_ENVS=0
if [ ! -z "${AS_HOSTNAME}" ] || [ ! -z "${AS_PORT}" ] || [ ! -z "${AS_HOSTLIST}" ] || \
[ ! -z "${TABLE_DESC_DIR}" ] || [ ! -z "${SPLIT_NUMBER}" ] || [ ! -z "${CACHE_TTL_MS}" ] || \
[ ! -z "${DEFAULT_SET_NAME}" ] || [ ! -z "${STRICT_SCHEMAS}" ] || [ ! -z "${RECORD_KEY_NAME}" ] || \
[ ! -z "${RECORD_KEY_HIDDEN}" ] || [ ! -z "${ENABLE_STATISTICS}" ] || [ ! -z "${INSERT_REQUIRE_KEY}" ] || \
[ ! -z "${CASE_INSENSITIVE_IDENTIFIERS}" ]; then
  AEROSPIKE_ENVS=1
fi

export AS_HOSTNAME=${AS_HOSTNAME:-docker.for.mac.host.internal}
export AS_PORT=${AS_PORT:-3000}
export AS_HOSTLIST=${AS_HOSTLIST}
export TABLE_DESC_DIR=${TABLE_DESC_DIR:-/etc/trino/aerospike}
export SPLIT_NUMBER=${SPLIT_NUMBER:-4}
export CACHE_TTL_MS=${CACHE_TTL_MS:-1800000}
export DEFAULT_SET_NAME=${DEFAULT_SET_NAME:-__default}
export STRICT_SCHEMAS=${STRICT_SCHEMAS:-false}
export RECORD_KEY_NAME=${RECORD_KEY_NAME:-__key}
export RECORD_KEY_HIDDEN=${RECORD_KEY_HIDDEN:-false}
export ENABLE_STATISTICS=${ENABLE_STATISTICS:-false}
export INSERT_REQUIRE_KEY=${INSERT_REQUIRE_KEY:-false}
export CASE_INSENSITIVE_IDENTIFIERS=${CASE_INSENSITIVE_IDENTIFIERS:-false}

export AS_TLS_ENABLED=${AS_TLS_ENABLED:-false}
export AS_TLS_STORE_TYPE=${AS_TLS_STORE_TYPE:-jks}
export AS_TLS_KEYSTORE_PATH=${AS_TLS_KEYSTORE_PATH}
export AS_TLS_KEYSTORE_PASSWORD=${AS_TLS_KEYSTORE_PASSWORD}
export AS_TLS_KEY_PASSWORD=${AS_TLS_KEY_PASSWORD}
export AS_TLS_TRUSTSTORE_PATH=${AS_TLS_TRUSTSTORE_PATH}
export AS_TLS_TRUSTSTORE_PASSWORD=${AS_TLS_TRUSTSTORE_PASSWORD}
export AS_TLS_FOR_LOGIN_ONLY=${AS_TLS_FOR_LOGIN_ONLY:-false}

if [ -f /tmp/aerospike.properties.template ] && [ $AEROSPIKE_ENVS -eq 1 ]; then
  render_template /tmp/aerospike.properties.template /etc/trino/catalog/aerospike.properties
fi

# uuidgen (uuid-runtime) is not in the Trino 484 image. The kernel uuid has
# the same format Trino accepts for node.id.
if [[ ! -r /proc/sys/kernel/random/uuid ]]; then
  printf '%s\n' "Cannot create a Trino node id; /proc/sys/kernel/random/uuid is not available" >&2
  exit 1
fi
TRINO_NODE_ID=$(cat /proc/sys/kernel/random/uuid)
export TRINO_NODE_ID
echo "TRINO_NODE_ID=$TRINO_NODE_ID"
render_template /tmp/trino.node.properties.template /etc/trino/node.properties

export TRINO_DISCOVERY_URI=${TRINO_DISCOVERY_URI:-http://localhost:8080}
if [[ -z "${TRINO_NODE_TYPE}" ]]; then
    echo "Configuring a single-node Trino cluster"
elif [[ $TRINO_NODE_TYPE == "coordinator" ]]; then
    echo "Configuring a coordinator Trino node"
    render_template /tmp/coordinator.config.properties.template /etc/trino/config.properties
elif [[ $TRINO_NODE_TYPE == "worker" ]]; then
    echo "Configuring a worker Trino node"
    render_template /tmp/worker.config.properties.template /etc/trino/config.properties
else 
    printf '%s\n' "Invalid TRINO_NODE_TYPE parameter: $TRINO_NODE_TYPE" >&2
    exit 1
fi

chown -R trino:trino /etc/trino

# /usr/lib/trino/bin/run-trino was removed in Trino 484. Upstream starts the
# server with the launcher. exec replaces this shell so the JVM is PID 1 and
# receives container stop signals.
exec /usr/lib/trino/bin/launcher run --etc-dir /etc/trino
