#!/usr/bin/env bash
set -euo pipefail

# Akatsuki Hetzner Firewall Rules
#
# Policy: DROP all inbound by default (IPv4 and IPv6), for the host and for containers, allow only:
#   - SSH (22) from anywhere
#   - HTTP (80) and HTTPS (443) from Cloudflare IPv4 ranges only
#   - Everything on loopback (services communicate via 127.0.0.1)
#   - Established/related connections (return traffic)
#
# All internal ports (MySQL, Redis, RabbitMQ, PostgreSQL, Vault,
# Prometheus, app services) are blocked from external access.

echo "Applying firewall rules..."

iptables -F INPUT
iptables -F OUTPUT
# Do not flush FORWARD — Docker manages its own FORWARD chain rules

iptables -P INPUT DROP
# FORWARD must be ACCEPT for Docker bridge networking (port publishing, cross-container traffic).
# INPUT doesn't cover containers: their published ports are reached through Docker's DNAT and FORWARD. DOCKER-USER
# below does.
iptables -P FORWARD ACCEPT
iptables -P OUTPUT ACCEPT

# Containers: nothing from the internet reaches them directly. nginx on the host reaches them at 127.0.0.1, and they
# reach each other over the Docker bridge, so drop what arrives on the public interface for them, except the answers to
# connections that they opened. Docker sends forwarded traffic through DOCKER-USER first and leaves its rules alone.
PUBLIC_INTERFACE=$(ip route get 1.1.1.1 | grep -oP 'dev \K\S+')
iptables -N DOCKER-USER 2>/dev/null || true
iptables -F DOCKER-USER
iptables -A DOCKER-USER -i "$PUBLIC_INTERFACE" -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
iptables -A DOCKER-USER -i "$PUBLIC_INTERFACE" -j DROP
iptables -A DOCKER-USER -j RETURN

# Loopback (all inter-service traffic)
iptables -A INPUT -i lo -j ACCEPT

# Without Docker's userland proxy, the container bridges accept packets addressed to 127.0.0.0/8 (route_localnet), so
# that nginx's connections to 127.0.0.1 reach containers through NAT. So a container could also reach services that
# listen on 127.0.0.1 only. Drop new connections to loopback addresses that arrive anywhere but lo; answers and NAT pass.
iptables -A INPUT ! -i lo -d 127.0.0.0/8 -m conntrack ! --ctstate RELATED,ESTABLISHED,DNAT -j DROP

# Docker bridge networks (containers reach host services via host.docker.internal)
iptables -A INPUT -s 172.17.0.0/16 -j ACCEPT
iptables -A INPUT -s 172.18.0.0/16 -j ACCEPT

# Established/related connections
iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

# SSH
iptables -A INPUT -p tcp --dport 22 -j ACCEPT

# ICMP (ping)
iptables -A INPUT -p icmp -j ACCEPT

# Cloudflare IPv4 ranges — https://www.cloudflare.com/ips/
CF_IPS=(
    "173.245.48.0/20"
    "103.21.244.0/22"
    "103.22.200.0/22"
    "103.31.4.0/22"
    "141.101.64.0/18"
    "108.162.192.0/18"
    "190.93.240.0/20"
    "188.114.96.0/20"
    "197.234.240.0/22"
    "198.41.128.0/17"
    "162.158.0.0/15"
    "104.16.0.0/13"
    "104.24.0.0/14"
    "172.64.0.0/13"
    "131.0.72.0/22"
)

for cidr in "${CF_IPS[@]}"; do
    iptables -A INPUT -p tcp -s "$cidr" --dport 80 -j ACCEPT
    iptables -A INPUT -p tcp -s "$cidr" --dport 443 -j ACCEPT
done

# Log dropped packets (rate-limited)
iptables -A INPUT -m limit --limit 5/min -j LOG \
    --log-prefix "iptables-dropped: " --log-level 4

# IPv6: same default-drop policy. No HTTP/HTTPS rules, because the Hetzner Cloud firewall only
# admits Cloudflare's IPv4 ranges on 80/443. ICMPv6 is required for neighbor discovery.
ip6tables -F INPUT
ip6tables -F OUTPUT
ip6tables -P INPUT DROP
ip6tables -P OUTPUT ACCEPT
ip6tables -A INPUT -i lo -j ACCEPT
ip6tables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
ip6tables -A INPUT -p tcp --dport 22 -j ACCEPT
ip6tables -A INPUT -p ipv6-icmp -j ACCEPT
ip6tables -A INPUT -m limit --limit 5/min -j LOG \
    --log-prefix "ip6tables-dropped: " --log-level 4

# Rules are not saved; systemd/akatsuki-firewall.service re-runs this script at boot.
echo "Firewall applied."
