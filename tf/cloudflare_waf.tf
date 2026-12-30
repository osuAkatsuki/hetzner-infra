# Cloudflare keeps all of a zone's custom rules in one ordered list, so this resource owns every
# custom rule of akatsuki.gg: add them here, not in the dashboard. The Free plan allows five.
resource "cloudflare_ruleset" "custom_rules" {
  zone_id = var.cloudflare_zone_id
  name    = "default"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = [
    # The lists of addresses are kept in the Cloudflare account
    {
      description = "2024-07-19 ddos ips block"
      expression  = "(ip.src in $2024_07_19_ddos_ips) or (ip.src in $2024_07_19_ddos_ips_2)"
      action      = "block"
    },

    # Scrapers posing as browsers change address on nearly every request, so neither rate limits nor
    # user agents stop them. cf.client.bot is true for the crawlers Cloudflare has verified, such as
    # search engines. The website ignores the case of paths, hence lower(). This comes before
    # "allow osu!", whose user agent anyone can send.
    {
      description = "Challenge visitors to profiles, except verified crawlers"
      expression  = "(http.host in {\"akatsuki.gg\" \"www.akatsuki.gg\"} and starts_with(lower(http.request.uri.path), \"/u/\") and not cf.client.bot)"
      action      = "managed_challenge"
    },

    # Scrapers that collect replays and beatmap pages from thousands of addresses, although robots.txt
    # disallows both. AS45102 is Alibaba Cloud. The second always sends the same outdated Chrome's
    # user agent. The third claims to come from Google in Chrome on Linux. osu.akatsuki.gg answers the
    # same addresses, and the game asks it for neither.
    {
      description = "Challenge scrapers of replays and beatmap pages"
      expression = join(" and ", [
        "http.host in {\"akatsuki.gg\" \"www.akatsuki.gg\" \"osu.akatsuki.gg\"}",
        "(starts_with(lower(http.request.uri.path), \"/b/\") or starts_with(lower(http.request.uri.path), \"/web/replays/\"))",
        "(${join(" or ", [
          "ip.src.asnum eq 45102",
          "http.user_agent eq \"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36\"",
          "(http.referer eq \"https://www.google.com/\" and http.user_agent eq \"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36\")",
        ])})",
      ])
      action = "managed_challenge"
    },

    # Lets the game past the rules below this one, and past Cloudflare's rate limits, managed rules
    # and bot protection
    {
      description = "allow osu!"
      expression  = "(http.user_agent eq \"osu!\")"
      action      = "skip"

      action_parameters = {
        ruleset = "current"
        phases = [
          "http_ratelimit",
          "http_request_firewall_managed",
          "http_request_sbfm",
        ]
      }

      logging = {
        enabled = true
      }
    },
  ]
}
