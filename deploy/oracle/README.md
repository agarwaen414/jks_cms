# Deploying to an Oracle Cloud Always Free VM

One arm64 VM runs everything: Caddy (HTTPS), Mishka CMS, and Postgres. The image is built on the
VM from this repository, so there's no registry and no CI secrets.

## 1. Create the VM

In the Oracle Cloud console, go to **Compute → Instances → Create instance**:

- **Image:** Canonical Ubuntu 24.04 (not "Minimal").
- **Shape:** Ampere → `VM.Standard.A1.Flex`, 2 OCPUs / 12 GB. Always Free covers up to 4 / 24 in
  total, so this leaves room for another VM.
- **Boot volume:** 100 GB (Always Free covers 200 GB of block storage in total).
- **Networking:** a public subnet with a public IPv4 address.
- **SSH key:** upload your public key.

"Out of host capacity" is common for A1. Retry later or try another availability domain.

**Recommended:** upgrade the account to Pay As You Go (Billing → Upgrade). Always Free resources
stay free, the capacity errors mostly go away, and Oracle no longer reclaims your VM when it sits
idle. A free-tier VM can be reclaimed if it stays under about 20% CPU, memory and network for 7
days, which a small CMS easily does. Set a budget alert at $1 so you see any unexpected charge.

## 2. Open ports 80 and 443

You have to open them in two places.

**In the VCN:** Networking → your VCN → the subnet's Security List → add ingress rules from
`0.0.0.0/0` for TCP 80, TCP 443, and UDP 443.

**On the VM:** Oracle's Ubuntu images ship iptables rules that reject everything except SSH, so
add these rules too:

```bash
sudo iptables -I INPUT 6 -p tcp --dport 80 -j ACCEPT
sudo iptables -I INPUT 6 -p tcp --dport 443 -j ACCEPT
sudo iptables -I INPUT 6 -p udp --dport 443 -j ACCEPT
sudo netfilter-persistent save
```

## 3. Install Docker and get the code

```bash
sudo apt-get update && sudo apt-get -y upgrade
sudo apt-get install -y git unattended-upgrades
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker ubuntu && exit       # log back in so the group applies

git clone https://github.com/agarwaen414/jks_cms.git ~/jks_cms
```

If the repo is private, use a read-only deploy key or `gh auth login` on the VM.

## 4. Point DNS at the VM

Create an A record for each domain that points to the VM's public IP. If you use Cloudflare, start
with "DNS only" (grey cloud). If you later switch to proxied (orange cloud), uncomment the
`trusted_proxies` block in `Caddyfile` so visitor IPs aren't all recorded as Cloudflare's.

## 5. Configure and start

```bash
cd ~/jks_cms/deploy/oracle
./init-env.sh cms.example.com you@example.com    # writes .env with fresh secrets
./deploy.sh                                       # first build takes 10–20 minutes
```

Copy `.env` into a password manager. It holds the database password and the signing keys. Losing
`CODE_SIGNING_KEY` means stored page code stops running until it's re-signed.

When the containers are up, open:

```
https://cms.example.com/install?token=<MISHKA_SETUP_TOKEN from .env>
```

and create the master user. Without that token, `/install` refuses every request.

## 6. Backups

```bash
crontab -e
# 15 3 * * * /home/ubuntu/jks_cms/deploy/oracle/backup.sh >> /home/ubuntu/backup.log 2>&1
```

This writes a `pg_dump` file and a tarball of `mishka_data` to `~/backups` every night and keeps
14 days of them. **Also copy them off the VM.** Use rclone to Oracle Object Storage or Cloudflare
R2, both of which have free tiers.

To restore:

```bash
docker compose exec -T db pg_restore -U mishka -d mishka_cms --clean --if-exists < db-XXXX.dump
docker compose stop app
docker compose run --rm --entrypoint sh -v ~/backups:/b app -c 'tar xzf /b/mishka_data-XXXX.tar.gz -C /app/mishka_data'
docker compose start app
```

## Updating

On your own machine:

```bash
git fetch upstream && git merge upstream/main
mix deps.get && mix ash.codegen <name>    # only if the build's migration guard asks for it
git push
```

Then on the VM:

```bash
~/jks_cms/deploy/oracle/deploy.sh
```

## Day to day

```bash
cd ~/jks_cms/deploy/oracle
docker compose ps
docker compose logs -f app
docker compose exec app /app/bin/mishka_cms remote    # IEx shell on the running node
```

## Using Neon or Supabase instead of the local Postgres

In `.env`, set `DATABASE_URL` to the provider's connection string (`ecto://...`) and set
`DATABASE_SSL=true`. Then delete the `db` service and the `depends_on: db` block from
`docker-compose.yml`.
