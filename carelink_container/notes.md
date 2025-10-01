docker ps --format "table {{.Names}}\t{{.Status}}\t{{.ID}}"

# ------------------------------------------------------------
## stop 
docker compose rm -sf carelink-proxy

docker build -t carelink-proxy:dev .

docker run -d \
  --name carelink-proxy-dev \
  -p 8081:8081 \
  --restart unless-stopped \
  carelink-proxy:dev \
  tail -f /dev/null


docker cp ./logindata.json carelink-proxy-dev:/logindata.json

docker exec -it carelink-proxy-dev ls -l /logindata.json


docker exec -it carelink-proxy-dev bash

python3 -u carelink_client2_proxy.py