# Version 5 of the Cloudflare provider renamed cloudflare_record. These keep the live records in
# state under their new type, and can go once they're applied.

moved {
  from = cloudflare_record.apex
  to   = cloudflare_dns_record.apex
}

moved {
  from = cloudflare_record.cname
  to   = cloudflare_dns_record.cname
}

moved {
  from = cloudflare_record.mx
  to   = cloudflare_dns_record.mx
}

moved {
  from = cloudflare_record.atproto
  to   = cloudflare_dns_record.atproto
}

moved {
  from = cloudflare_record.travel_cmyui_xyz
  to   = cloudflare_dns_record.travel_cmyui_xyz
}
