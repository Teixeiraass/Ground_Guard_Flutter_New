#!/bin/bash
# Runs the app against the API on this Mac. The Mac's IP changes with the
# Wi-Fi network, so it is detected here. Phone and Mac must share the network.
# Usage: scripts/run_local.sh [extra flutter run args, e.g. -d <device-id>]

IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)
if [ -z "$IP" ]; then
  echo "Não encontrei o IP do Mac. Ele está conectado a uma rede Wi-Fi?" >&2
  exit 1
fi

PORT=${API_PORT:-8080}
if ! curl -s -o /dev/null --max-time 3 "http://$IP:$PORT/api/v1/helper"; then
  echo "A API não respondeu em http://$IP:$PORT. Ela está rodando? (make server)" >&2
  exit 1
fi

echo "Usando a API em http://$IP:$PORT"
flutter run --dart-define=APP_ENV=local --dart-define=API_HOST="$IP" --dart-define=API_PORT="$PORT" "$@"
