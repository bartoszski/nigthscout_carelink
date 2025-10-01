# 1) Set up Docker repo
sudo apt-get update -y
sudo apt-get install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
 | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo $VERSION_CODENAME) stable" \
 | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

# 2) Install Docker + Compose plugin
sudo apt-get update -y
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 3) Optional: run docker without sudo (then re-open your SSH session)
sudo usermod -aG docker $USER
newgrp docker

# 4) Verify
docker --version
docker compose version



sudo fallocate -l 2G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
# be conservative about swapping
echo 'vm.swappiness=10' | sudo tee /etc/sysctl.d/99-swappiness.conf
sudo sysctl -p /etc/sysctl.d/99-swappiness.conf

-----------------------------


mkdir -p ~/nightscout && cd ~/nightscout

# 1) Generate a strong API secret and save in .env
echo "API_SECRET=$(openssl rand -hex 24)" > .env
echo "TZ=Europe/Warsaw" >> .env

# 2) Create docker-compose.yml
cat > docker-compose.yml <<'YAML'
version: "3.8"

services:
  mongo:
    image: mongo:4.4
    command: ["mongod","--wiredTigerCacheSizeGB","0.3","--bind_ip","0.0.0.0"]
    restart: unless-stopped
    volumes:
      - mongo-data:/data/db
    networks: [ns]

  nightscout:
    image: nightscout/cgm-remote-monitor:latest
    depends_on: [mongo]
    restart: unless-stopped
    environment:
      # Local Mongo inside the compose network
      MONGO_CONNECTION: mongodb://mongo:27017/nightscout
      # Loaded from .env
      API_SECRET: ${API_SECRET}
      TZ: ${TZ}
      DISPLAY_UNITS: mg/dl
    ports:
      - "1337:1337"   # temporary; we'll move to HTTPS later
    networks: [ns]

networks:
  ns:

volumes:
  mongo-data:
YAML

------------

export NS_URL="https://nightscoutalus.duckdns.org"      # or https://ns.yourdomain.com
export NS_TOKEN="pixel-0802ab70fe97a4a9"
# optional tweaks:
export INTERVAL_S=10
export START_SGV=115
python3 ~/nightscout/cgm_sim.py


# Get your compose network name (likely nightscout_ns)
docker network ls | grep nightscout

# Start tunnel in background
docker run -d --name ns-tunnel --restart unless-stopped \
  --network=nightscout_ns cloudflare/cloudflared:latest \
  tunnel --no-autoupdate --url http://nightscout:1337

# Grab the URL
docker logs ns-tunnel 2>&1 | grep -o 'https://[^ ]*trycloudflare.com' | tail -1

------------ HTTPS 

account
bartosz.moszczynski@gmail.com
type
free
token
a2addbdd-bc8d-4e1b-9e7d-776f9e35b99a
token generated
1 hour ago
created date
21 Sep 2025, 09:49:06


nightscoutalus.duckdns.org


sudo tee /usr/local/bin/duckdns-update.sh >/dev/null <<'SH'
#!/usr/bin/env bash
# Update DuckDNS record to the public IP of this instance.
DOMAIN="nightscoutalus"
TOKEN="a2addbdd-bc8d-4e1b-9e7d-776f9e35b99a"

curl -s "https://www.duckdns.org/update?domains=${DOMAIN}&token=${TOKEN}&ip=" \
  | grep -qi "OK" && echo "$(date) OK" || echo "$(date) FAIL"
SH
sudo chmod +x /usr/local/bin/duckdns-update.sh

/usr/local/bin/duckdns-update.sh

ubuntu@ip-172-31-24-230:~/nightscout$ cat /usr/local/bin/duckdns-update.sh
#!/usr/bin/env bash
# Update DuckDNS record to the public IP of this instance.
DOMAIN="nightscoutalus"
TOKEN="a2addbdd-bc8d-4e1b-9e7d-776f9e35b99a"

curl -s "https://www.duckdns.org/update?domains=${DOMAIN}&token=${TOKEN}&ip=" \
  | grep -qi "OK" && echo "$(date) OK" || echo "$(date) FAIL"



---mongo

use nightscout;

// 1) Compute the cutoff (now - 12h)
var cutoff = new Date(Date.now() - 36*60*60*1000);

// 2) PREVIEW: show a few matches (older than 12h by dateString)
db.entries.find(
  {
    $expr: {
      $lt: [
        { $dateFromString: { dateString: "$dateString" } },
        cutoff
      ]
    }
  },
  { sgv:1, dateString:1 }
).sort({ dateString: -1 }).limit(10);

// 3) COUNT them
db.entries.countDocuments({
  $expr: {
    $lt: [
      { $dateFromString: { dateString: "$dateString" } },
      cutoff
    ]
  }
});

// 4) (Optional) DELETE them  ⚠️ irreversible
//    Remove the /* ... */ to execute for real.
 /* 
 
 db.entries.deleteMany({
      $expr: {
        $lt: [
          { $dateFromString: { dateString: "$dateString" } },
          cutoff
        ]
      }
    }); 
    
 $expr: { $lt: [ { $dateFromString: { dateString: "$dateString" } },cutoff]}}); 

    */



docker compose exec mongo mongo --quiet nightscout --eval '
var cutoff=new Date(Date.now()-24*60*60*1000);
printjson(db.entries.countDocuments({ $expr:{ $lt:[ { $dateFromString:{dateString:"$dateString"} }, cutoff ] } }));'

docker compose exec mongo mongo --quiet nightscout --eval '
var cutoff=new Date(Date.now()-10*60*60*1000);
  db.entries.deleteMany({$expr: { $lt: [ { $dateFromString: { dateString: "$dateString" } },cutoff]}}); '
--- docker 

docker compose ps --format 'table {{.Service}}\t{{.State}}\t{{.Publisher