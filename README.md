# smol — minimal NixOS server image

## Artifacts

- `result/smol.img` — raw UEFI disk image (~704 MiB uncompressed)
- `result-zst/smol.img.zst` — zstd-compressed image (~147 MiB)
- System closure: ~361 MiB

Partitioning: GPT, p1 = 64M ESP (FAT32), p2 = ext4 root. Bootloader: Limine (UEFI, no GRUB/systemd-boot).

## Build

```bash
cd /home/user/nixos-minimal
nix build .#raw-efi        # result/smol.img
nix build .#compressed     # result-zst/smol.img.zst
```

`result` and `result-zst` are symlinks to the latest successful build.

## How it is minimized

- `profiles/minimal.nix` + `profiles/perlless.nix` (no Perl, etc overlay + userborn).
- `nix.enable = false`, no Nix/channel on target (appliance-style image).
- Limine with Rust installer (`enableNg`) instead of systemd-boot (whose installer pulls Python + Nix) and instead of GRUB.
- Slim `systemd.override` (no docs, hwdb, bootloader, homed, importd, etc.).
- `/lib/modules` tree removed from stage-2; only explicitly listed modules are in initrd:
  virtio, ahci, nvme, ext4, vfat, overlay, erofs, loop, nls_cp437/iso8859-1/utf8,
  virtio_net, e1000, e1000e, r8169, af_packet.
- No growpart (avoids cloud-utils-guest/python), no nano, no sudo, no udev hwdb.
- SSH host key only ed25519; root key from config; console autologin for debugging.
- `make-disk-image.nix` called with `copyChannel = false`, `bootSize = 64M`, `additionalSpace = 32M`.
- userborn postStart fixes `/etc/shadow` permissions to 0600; only `unix_chkpwd` wrapper kept.

## Tested in QEMU (UEFI)

- Limine -> kernel -> initrd -> switch-root -> multi-user target.
- root autologin on ttyS0 works.
- systemd-networkd gets DHCP lease (10.0.2.15 in QEMU user net).
- sshd active, listens on port 22, banner `SSH-2.0-OpenSSH_10.6`.

Test command used:

```bash
qemu-system-x86_64 -machine q35 -accel tcg,thread=multi -cpu max -smp 2 -m 1024 \
  -display none -serial stdio -monitor none -no-reboot \
  -bios /nix/store/v3yi1z89arvy4045d35jd3sknlg0phri-OVMF-202611-fd/FV/OVMF.fd \
  -drive file=/tmp/opencode/rw.img,format=raw,if=virtio \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=n0
```

## Important

- Replace the placeholder root SSH public key in `configuration.nix` before use.
- The image is VM-oriented (only the listed initrd modules are available at runtime; `/lib/modules` is absent).
- `root` has an empty local password and tty autologin for first-boot debugging; SSH still requires a key (`PasswordAuthentication = false`, `PermitRootLogin = prohibit-password`).
- Firewall is disabled and Nix is not installed on target.
