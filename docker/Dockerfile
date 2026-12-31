FROM nvidia/cuda:13.0.3-runtime-ubuntu24.04

ARG O12_REV=unknown

RUN apt-get update \
 && apt-get install -y --no-install-recommends libibverbs1 ibverbs-providers curl python3 ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY engine/ /tmp/engine/
RUN cd /tmp/engine \
 && sha256sum -c engine.sha256 \
 && mkdir -p /opt/oceans12 \
 && tar -xzf oceans12-engine.tar.gz -C /opt/oceans12 \
 && rm -rf /tmp/engine

COPY weights.sha256 /opt/oceans12/weights.sha256
COPY tools/closer-weights.py tools/closer-weights.json /opt/oceans12/

ENV LD_LIBRARY_PATH=/opt/oceans12:/usr/local/cuda/lib64

RUN out="$(ldd /opt/oceans12/libds41j.so /opt/oceans12/janght-serve /opt/oceans12/ds41j_worker /opt/oceans12/ds41j_pack)" \
 && printf '%s\n' "$out" \
 && ! printf '%s\n' "$out" | grep -F "not found"

LABEL org.oceans12.revision="${O12_REV}"
