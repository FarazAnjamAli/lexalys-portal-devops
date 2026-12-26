#!/bin/bash
# Monitoring stack on the master machine (Assignment 4, Part II)
set -e
cd "$(dirname "$0")"
docker network create monitoring 2>/dev/null || true
docker volume create prometheus-data >/dev/null
docker volume create grafana-data >/dev/null

docker run -d --name blackbox --restart unless-stopped --network monitoring \
  -p 9115:9115 prom/blackbox-exporter:latest

docker run -d --name alertmanager --restart unless-stopped --network monitoring \
  -p 9093:9093 -v "$PWD/alertmanager.yml":/etc/alertmanager/alertmanager.yml:ro \
  prom/alertmanager:latest

docker run -d --name prometheus --restart unless-stopped --network monitoring \
  -p 9090:9090 \
  -v "$PWD/prometheus.yml":/etc/prometheus/prometheus.yml:ro \
  -v "$PWD/alerts.yml":/etc/prometheus/alerts.yml:ro \
  -v prometheus-data:/prometheus \
  prom/prometheus:latest --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/prometheus --web.enable-lifecycle

docker run -d --name grafana --restart unless-stopped --network monitoring \
  -p 3000:3000 \
  -v grafana-data:/var/lib/grafana \
  -v "$PWD/grafana/provisioning":/etc/grafana/provisioning:ro \
  -v "$PWD/grafana/dashboards":/var/lib/grafana/dashboards:ro \
  grafana/grafana:latest
