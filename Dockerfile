# The official image, with our settings. To upgrade Loki, change the version and its sha256 together.
FROM docker.io/grafana/loki:3.7.11@sha256:4c86f2ad5003304c8da84d29da2279b04eb999d716f8089c88e4fa4a44b0781e
COPY config/ /config/
USER 10001
EXPOSE 8080
ENTRYPOINT ["/usr/bin/loki", "-config.file=/config/loki.yaml", "-config.expand-env=true"]
