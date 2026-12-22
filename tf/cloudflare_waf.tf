# Cloudflare keeps all of a zone's custom security rules in one ordered list, so this resource owns
# every rule of akatsuki.gg: add rules here, not in the dashboard.
resource "cloudflare_ruleset" "custom_rules" {
  zone_id = var.cloudflare_zone_id
  name    = "Custom rules"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  # Scrapers posing as browsers change address on every request, so neither rate limits nor user
  # agents stop them. cf.client.bot is true for the crawlers Cloudflare has verified, such as
  # search engines.
  rules {
    description = "Challenge visitors to profiles, except verified crawlers"
    expression  = "(http.host in {\"akatsuki.gg\" \"www.akatsuki.gg\"} and starts_with(http.request.uri.path, \"/u/\") and not cf.client.bot)"
    action      = "managed_challenge"
  }
}
