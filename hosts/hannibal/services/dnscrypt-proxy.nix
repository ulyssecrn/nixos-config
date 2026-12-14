{ config, pkgs, ... }:

{
  # Local DoH proxy. Pi-hole forwards to 127.0.0.1#5053; dnscrypt-proxy
  # speaks DoH upstream to non-profit resolvers. mullvad-doh was retired and
  # Quad9 answers REFUSED to the home IP, which left DNS dead.
  services.dnscrypt-proxy = {
    enable = true;
    settings = {
      listen_addresses = [ "127.0.0.1:5053" ];

      server_names = [
        "fdn"
        "dns.digitale-gesellschaft.ch"
        "nic.cz"
        "wikimedia"
      ];

      # Refuse any resolver that doesn't meet these
      require_dnssec = true;
      require_nolog = true;
      require_nofilter = true;

      # Plain-DNS bootstrap for fetching the resolver list and DoH endpoints
      # on first start.
      bootstrap_resolvers = [ "1.1.1.1:53" "80.67.169.12:53" ];

      sources.public-resolvers = {
        urls = [
          "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
        ];
        cache_file = "/var/cache/dnscrypt-proxy/public-resolvers.md";
        minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
        refresh_delay = 73; # hours
      };
    };
  };
}
