{ ... }:

{
  # ulysse.corne.sh: static Zola site from github:ulyssecrn/website, served by
  # Caddy from the Nix store. Same path as calibre/jellyfin: a Pangolin resource
  # targets http://10.253.0.4:8095 over the `pangolin` WG interface, so there is
  # no *.corne.sh vhost in caddy.nix. Pangolin's own auth must be OFF.
  # Update: nix flake update website && nrs
  services.ulysse-site = {
    enable = true;
    port = 8095;   # not 8090: sabnzbd.ini serves HTTPS there
    firewallInterface = "pangolin";
    # Unlisted files kept out of the public website repo (portfolio, photos).
    # Copy in by hand: sudo install -m644 <file> /var/lib/ulysse-site/private/p/
    privateDir = "/var/lib/ulysse-site/private";
  };
}
