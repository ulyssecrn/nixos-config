{ ... }:

{
  # sabnzbd, native (was the binhex/arch-sabnzbd OCI container).
  #
  # With allowConfigWrite the module builds /var/lib/sabnzbd/sabnzbd.ini at
  # every start by merging the existing file with `settings` (settings win).
  # So servers, credentials, API keys, categories and host_whitelist live only
  # in that file, edited through the web UI, never in this public repo. What is
  # declared here is what the module would otherwise reset to its own defaults
  # (host 127.0.0.1, port 8080, no bandwidth cap, config version 4…).
  #
  # Moved from /srv/appdata/binhex-sabnzbd on 2026-12-05. Copy the state
  # before the first start, or the merge starts from an empty ini and
  # sabnzbd generates fresh API keys:
  #   sudo systemctl stop sabnzbd
  #   sudo install -d -m 700 -o sabnzbd -g users /var/lib/sabnzbd
  #   sudo cp -a /srv/appdata/binhex-sabnzbd/{sabnzbd.ini,admin,logs} /var/lib/sabnzbd/
  services.sabnzbd = {
    enable = true;
    configFile = null;  # atilla's stateVersion 25.11 still defaults it to a path
    allowConfigWrite = true;
    openFirewall = true;
    # Run with primary group `users` (gid 100) so completed downloads land
    # group-owned by gid 100 — readable + hardlinkable by the arr containers
    # (which run PGID 100), same as the binhex UMASK=000/PGID=100 setup.
    group = "users";

    settings.misc = {
      host = "0.0.0.0";
      port = 8070;
      bandwidth_max = "125M";
      bandwidth_perc = 70;
      cache_limit = "4G";
      config_conversion_version = 5;
      notified_new_skin = 2;
      # Caddy terminates on :8070; the old container's :8090 https listener is
      # dropped (the module turns enable_https off without a cert path).
    };
  };

  systemd.services.sabnzbd.serviceConfig = {
    # group-writable output so the gid-100 arrs can hardlink completed files
    UMask = "0002";
    # recreate the container's download path inside this unit's namespace only
    BindPaths = [ "/srv/media/usenet:/media/usenet" ];
  };

  systemd.services.sabnzbd.unitConfig.RequiresMountsFor = [ "/srv/media" ];
}
