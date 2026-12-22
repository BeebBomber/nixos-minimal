{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [
    "${modulesPath}/profiles/minimal.nix"
    "${modulesPath}/profiles/perlless.nix"
  ];

  system.stateVersion = "26.11";

  # Appliance/server basics without importing image-based-appliance.nix:
  # that profile sets system.switch.enable = false, which breaks the
  # make-disk-image VM (it runs switch-to-configuration during image build).
  nix.enable = false;
  nix.channel.enable = false;
  services.timesyncd.enable = false;
  systemd.oomd.enable = false;
  users.mutableUsers = false;
  networking.useNetworkd = lib.mkDefault true;

  # --- Boot: Limine (UEFI), no GRUB, no systemd-boot --------------------
  # systemd-boot's installer is a Python script that references Nix itself
  # (python3 + boost + icu + nix-store = ~250 MiB of closure). Limine's Rust
  # installer (enableNg) has no such dependencies.
  boot.loader.grub.enable = lib.mkForce false;
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.limine = {
    enable = true;
    enableNg = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
    enableEditor = false;
    style.wallpapers = [ ];
    style.graphicalTerminal.enable = false;
  };
  boot.loader.efi.canTouchEfiVariables = false;

  # No growpart: its service pulls cloud-utils-guest -> python3 (~145 MiB).
  boot.growPartition = lib.mkForce false;

  # Drop everything not needed for our tiny udev/systemd server.
  programs.nano.enable = false;
  programs.nano.defaultEditor = false;
  security.sudo.enable = false;
  security.enableWrappers = true;
  # Keep only unix_chkpwd (needed by PAM/login); drop the rest of the wrappers.
  security.wrappers = {
    newgidmap.enable = false;
    newuidmap.enable = false;
    newgrp.enable = false;
    sg.enable = false;
    su.enable = false;
  };
  environment.etc."udev/hwdb.bin".enable = false;

  # userborn creates /etc/shadow with mode 0000, which breaks login/PAM.
  systemd.services.userborn.postStart = ''
    chmod 0600 /etc/shadow
    chmod 0644 /etc/passwd /etc/group
  '';

  # Only the modules we explicitly list go into initrd.
  boot.initrd.includeDefaultModules = false;

  # --- Drop the huge kernel-modules tree from the system closure ---------
  # Runtime module loading is disabled; everything needed to mount the root
  # filesystem and bring up the network must be in initrd.
  system.systemBuilderCommands = lib.mkAfter ''
    rm -f $out/kernel-modules
  '';

  boot.initrd.availableKernelModules = lib.mkForce [
    # storage
    "virtio_pci" "virtio_blk" "virtio_scsi"
    "ahci" "nvme" "sd_mod" "sr_mod"
    "ext4" "vfat" "overlay" "erofs" "loop"
    "nls_cp437" "nls_iso8859-1" "nls_utf8"
    # network
    "virtio_net" "e1000" "e1000e" "r8169" "af_packet"
    # console / basic
    "virtio_console"
  ];

  # Since /lib/modules is stripped from stage-2, load everything we need
  # while the initrd still has its (small) module tree.
  boot.initrd.kernelModules = [
    "overlay" "ext4" "vfat" "erofs" "loop"
    "nls_cp437" "nls_iso8859-1" "nls_utf8"
    "virtio_pci" "virtio_blk" "virtio_net" "virtio_console"
    "sd_mod" "ahci" "nvme" "e1000" "e1000e" "r8169" "af_packet"
  ];

  # Slim systemd (built without stuff we do not use).
  systemd.package = pkgs.systemd.override {
    withBootloader = false;
    withEfi = false;
    withDocumentation = false;
    withHwdb = false;
    withOpenSSL = false;
    withLibarchive = false;
    withVConsole = true;
    withApparmor = false;
    withAudit = false;
    withCompression = true;
    withCoredump = true;
    withCryptsetup = false;
    withFido2 = false;
    withFirstboot = false;
    withHomed = false;
    withImds = false;
    withImportd = false;
    withMachined = true;
    withOomd = false;
    withPolkit = false;
    withPortabled = false;
    withQrencode = true;
    withRepart = false;
    withShellCompletions = false;
    withSysinstall = false;
    withSysupdate = false;
    withTimedated = false;
    withTimesyncd = false;
    withTpm2Tss = false;
    withUserDb = false;
    withVmspawn = false;
    withKexectools = false;
    withLibBPF = false;
    vmlinux-btf = null;
    withLibidn2 = false;
    withPasswordQuality = false;
    withHostnamed = false;
    withLocaled = false;
  };

  # Serial console output for QEMU / headless servers.
  boot.kernelParams = [ "console=tty0" "console=ttyS0,115200n8" ];

  # --- Networking + SSH ---------------------------------------------------
  networking.hostName = "smol";
  networking.useDHCP = lib.mkDefault true;

  services.openssh = {
    enable = true;
    # Only ed25519: faster first boot (no RSA-4096 / mldsa keygen under TCG).
    hostKeys = [
      { path = "/etc/ssh/ssh_host_ed25519_key"; type = "ed25519"; }
    ];
    settings = {
      PermitRootLogin = "prohibit-password";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # Serial console root shell for debugging / first boot.
  services.getty.autologinUser = "root";

  # Replace this placeholder with your real public key before deploying!
  users.users.root.initialHashedPassword = "";
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAAANzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl placeholder-replace-me"
  ];

  # --- Size trimming ------------------------------------------------------
  environment.systemPackages = with pkgs; [
    bashInteractive coreutils findutils gnugrep gnused iproute2 util-linux
  ];
  hardware.enableAllFirmware = false;
  hardware.enableRedistributableFirmware = false;
  networking.firewall.enable = false;

  # Name the generated disk images.
  image.modules.raw-efi = { image.baseName = "smol"; };
  image.modules.qemu-efi = { image.baseName = "smol"; };
}
