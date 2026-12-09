#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
ARG TRINO_VERSION=484

FROM trinodb/trino:${TRINO_VERSION}

ARG CONNECTOR_VERSION=4.8.1-484

# trinodb/trino:484 is a Red Hat hardened image (hi/core-runtime). It has
# bash, coreutils, curl, and a JDK, and it has no package manager, so
# apt-get cannot install unzip, wget, uuidgen, or envsubst. curl and jar
# are already on PATH. USER root is sufficient to install the plugin; the
# hardened image does not require a root group name.
USER root
RUN set -eux; \
    BASE_VERSION=$(echo "$CONNECTOR_VERSION" | cut -d '-' -f 1); \
    curl -fsSL -o /tmp/aerospike.zip \
      "https://www.aerospike.com/artifacts/enterprise/aerospike-trino/${BASE_VERSION}/aerospike-trino-${CONNECTOR_VERSION}.zip"; \
    rm -rf /tmp/aerospike-plugin; \
    mkdir -p /tmp/aerospike-plugin; \
    (cd /tmp/aerospike-plugin && jar xf /tmp/aerospike.zip); \
    mv "/tmp/aerospike-plugin/trino-aerospike-${CONNECTOR_VERSION}" /usr/lib/trino/plugin/aerospike; \
    chown -R trino:trino /usr/lib/trino/plugin/aerospike; \
    rm -rf /tmp/aerospike.zip /tmp/aerospike-plugin

COPY --chown=trino:trino docker/etc /etc/trino
COPY template setup.sh /tmp/

RUN chmod 0777 /tmp/setup.sh

USER trino:trino

CMD ["/tmp/setup.sh"]
