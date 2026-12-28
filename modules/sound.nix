{ pkgs, ... }: {
  # Enable sound with pipewire.
  #sound.enable = false;
  services.pulseaudio.enable = false;

  services = {
    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      # JACK applications: run them through `pw-jack` (installed below)
      # instead of the deprecated global `jack.enable` LD_LIBRARY_PATH hack.

      # use the example session manager (no others are packaged yet so this is enabled by default,
      # no need to redefine it in your config for now)
      #media-session.enable = true;
      #wireplumber.enable = true;

      # Avoid rtkit's hard 200 ms RLIMIT_RTTIME SIGKILL during CPU/HPET stalls.
      extraConfig.pipewire."10-no-rt" = {
        "context.properties"."module.rt" = false;
      };
    };
  };

  environment.systemPackages = [ pkgs.pipewire.jack ];
}
