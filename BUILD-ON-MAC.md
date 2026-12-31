# Building all of WigNix on an Apple Silicon Mac, from scratch

This builds every WigNix tree on one Apple Silicon Mac and publishes everything from it:

- the x86_64 tree: one repository for the ThinkPad W520, the Mac Pro 6,1 and the ThinkPad X1 Nano, with a disc for each;
- the i586 tree: the ThinkPad 770 and its disk image;
- the website.

It is how the WigNix build machine (a Mac Studio, M1 Max) is set up. Nothing in it depends on files outside the GitHub repositories, apart from the two signing keys (step 9).

`BUILD.md` describes the build itself; this file adds how to get an x86_64 build machine on an ARM Mac.

## How it works

- **The VM:** a Linux VM can only be ARM (aarch64) on Apple Silicon, so the VM is Void Linux aarch64.
- **The build userland:** an x86_64 Void userland in `/x86` inside it, run through **Rosetta for Linux**. To xbps-src it is an ordinary x86_64 machine: no cross compilers and no emulator for 64-bit code.
- **32-bit x86 code:** Rosetta does not run it, so the VM's own `qemu-user` does (emulated, so slower). That covers the i586 tree's build steps and the x86_64 tree's i686 chroot, which builds the 32-bit set for Steam.
- **The `x86` command** enters the userland. It uses `bwrap` (pivot_root) rather than chroot, because the kernel refuses new user namespaces inside a chroot, and xbps-src builds in user namespaces.

The helper files are in `mac/` beside this file.

## Every build VM the same way

Each build VM is set up by the same scripts and run by the same `wignix` command; only its **role** differs:

| role | builds | VM |
|---|---|---|
| `all` | every tree | the Mac Studio, until the work is split |
| `x86_64` | the x86_64 tree: kernels, packages, the 32-bit set, the three discs | the Mac Studio |
| `i586` | the i586 tree and the ThinkPad 770 image | the Mac mini |

One VM publishes (`PUBLISH=yes`): it holds the repository keys and the website, and the i586 VM sends it its results. The role lives in `/etc/wignix-vm.conf` (`mac/wignix-vm.conf` explains it).

**Standard sizes** (UTM: Virtualize → Linux → Use Apple Virtualization → Enable Rosetta):

| Mac | virtual CPUs | memory | disk | swap |
|---|---|---|---|---|
| Mac Studio, M1 Max, 32 GB | 8 | 24 GB | 300 GB | 8 GB |
| Mac mini, M2 Pro, 16 GB | the performance cores (6 or 8) | 11 GB | 200 GB | 8 GB |

- **CPUs:** one per performance core. More than the chip's physical cores makes VMs slower.
- **Memory:** leave macOS about 5 GB.
- **Network:** UTM's default (Shared) works: the VMs reach each other through their Macs (`PEER_JUMP`). Bridged gives each VM its own address on the network instead.

**Scripted setup of a new VM:**

1. **The VM:** create it in UTM with the sizes above and boot Void's aarch64 glibc live ISO.
2. **Install** (live system, as root, password `voidlinux`). This wipes the disk:
   ```
   xbps-fetch https://raw.githubusercontent.com/ndhingra99/wignix-mklive/x86_64/mac/install-vm.sh
   AUTHORIZED_KEY="ssh-ed25519 AAAA… you@host" sh install-vm.sh mini-build
   ```
   root and dev get the password `wignix`. Remove the ISO in UTM, then reboot.
3. **Set up** (as root, on the installed VM). This clones `wignix-mklive` and runs the setup for the role (here the Mac mini as the i586 VM, with the Mac Studio's VM as its peer):
   ```
   su dev -c 'git clone -b x86_64 https://github.com/ndhingra99/wignix-mklive.git ~/wignix/x86_64/wignix-mklive'
   sh /home/dev/wignix/x86_64/wignix-mklive/mac/setup-vm.sh i586 no dev@192.168.64.4 user@192.168.111.4
   ```
   It does steps 3 to 6 below: swap, Rosetta and qemu-user, `/x86` with its host tools, the `x86` and `wignix` commands, and the trees for the role. It is safe to rerun. `setup-vm.sh --check` lists what is missing and changes nothing.
4. **Keys** (as dev):
   - The SSH key that GitHub and the peer accept, in `~/.ssh`.
   - On an `x86_64` or `all` VM, the module-signing key; on the publishing VM, the repository keys (step 9).
5. **Run** (as dev):
   - On an i586 VM, first `wignix fetch-base`. It copies the 85 x86_64 packages its build root is made from, from the peer.
   - Then `wignix start`.

**Operation, the same on every VM** (as dev):

| command | does |
|---|---|
| `wignix status` | what is building, failures, package counts, disk, memory; any download from Void's binary repositories shows as a count |
| `wignix start` | the build chain for the role, in tmux session `wignix`; it runs a copy of `mac/build-chain.sh`, so a pull can never change a running script |
| `wignix stop` | stops it. Every step resumes where it stopped. |
| `wignix attach` | watch it (detach: ctrl-b d) |
| `wignix pull` | updates every tree from GitHub (stop first) |
| `wignix fetch-base` | i586 VM: the x86_64 packages for its build root, from the peer |
| `wignix send` | i586 VM: its packages, sources and image to the peer, which publishes them |

The numbered steps below are what the scripts do, by hand.

## 1. The VM

In UTM:

1. Create a VM: Virtualize, then Linux, then **Use Apple Virtualization**, then **Enable Rosetta**.
2. Give it the CPU, memory and disk above.
3. Boot Void's aarch64 glibc live ISO.

## 2. Install Void aarch64

Log in to the live system as root, password `voidlinux`, then:

```
D=/dev/vda R=https://repo-default.voidlinux.org/current/aarch64
sfdisk --wipe always $D <<P
label: gpt
size=512MiB, type=uefi, name=efi
type=linux, name=root
P
mkfs.vfat -F32 -n EFI ${D}1 && mkfs.ext4 -L void ${D}2
mount ${D}2 /mnt && mkdir -p /mnt/boot/efi /mnt/var/db/xbps/keys && mount ${D}1 /mnt/boot/efi
cp -a /var/db/xbps/keys/. /mnt/var/db/xbps/keys/
XBPS_ARCH=aarch64 xbps-install -Sy -r /mnt -R $R base-system linux grub-arm64-efi openssh dhcpcd sudo
```

Write `/mnt/etc/fstab` with the two partitions' UUIDs (`blkid`), and set `/mnt/etc/hostname`. Then, in `xchroot /mnt`:

- **Locale:** `en_US.UTF-8` in `/etc/default/libc-locales`, then `xbps-reconfigure -f glibc-locales`.
- **Timezone:** the `/etc/localtime` link.
- **Users:**
  - `passwd` (root);
  - `useradd -m -G wheel dev`, then `passwd dev`;
  - `%wheel ALL=(ALL:ALL) ALL` in `/etc/sudoers.d/wheel`.
- **Services:** `ln -s /etc/sv/sshd /etc/sv/dhcpcd /etc/runit/runsvdir/default/`.
- **Boot loader:**
  - `grub-install --target=arm64-efi --efi-directory=/boot/efi --bootloader-id=void`;
  - again with `--removable` (the Apple Virtualization firmware may not keep boot entries);
  - then `xbps-reconfigure -fa`.

Remove the ISO from the VM in UTM, then reboot.

## 3. Swap, Rosetta and qemu-user (on the VM, as root)

```
fallocate -l 8G /swapfile && chmod 600 /swapfile && mkswap /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
mkdir -p /mnt/rosetta
echo 'rosetta /mnt/rosetta virtiofs ro,nofail 0 0' >> /etc/fstab
xbps-install -S qemu-user-static xtools-minimal bubblewrap tmux
install -m755 mac/rc.local /etc/rc.local && sh /etc/rc.local
```

`rc.local` runs at every boot. It mounts Rosetta (UTM shares it with the tag `rosetta`) and registers two interpreters with `binfmt_misc`, both with flags `CF`, so they also work inside chroots and namespaces:

| interpreter | runs |
|---|---|
| `/mnt/rosetta/rosetta` | x86_64 programs |
| `/usr/bin/qemu-i386` | 32-bit x86 programs (i386, i486) |

Check: `cat /proc/sys/fs/binfmt_misc/rosetta /proc/sys/fs/binfmt_misc/qemu-i386` (both say `enabled`).

## 4. The x86_64 userland

```
mkdir -p /x86/var/db/xbps/keys && cp -a /var/db/xbps/keys/. /x86/var/db/xbps/keys/
XBPS_ARCH=x86_64 xbps-install -Sy -r /x86 -R https://repo-default.voidlinux.org/current base-voidstrap bash
cp /etc/resolv.conf /x86/etc/
xchroot /x86 xbps-reconfigure -a
xchroot /x86 useradd -m -u 1000 dev
install -m755 mac/x86 /usr/local/bin/x86
```

The package scripts fail during the first install: Rosetta needs `/proc`, and a bare `-r` install has none. `xchroot` mounts it, and `xbps-reconfigure -a` finishes them.

`x86` runs a shell in the userland (or `x86 <command>`). Use `sudo x86 …` for root. `/home` is shared, so `~/wignix` and `~/.ssh` are the same inside and out. It also sets `LANG=C.UTF-8` when no locale is set; xbps cannot package file names such as `Főtanúsítvány.crt` without one.

Check: `x86 uname -m` says `x86_64`.

## 5. Host tools in the userland

```
sudo x86 xbps-install -Sy file binutils findutils make gawk bash sed gcc gcc-ada \
    perl bsdtar gzip patch util-linux pkg-config git rsync curl openssh xz zstd \
    squashfs-tools xorriso mtools dosfstools openssl xtools-minimal \
    base-devel python3 gperf help2man \
    zlib-devel libzstd-devel gmp-devel mpfr-devel libmpc-devel acl-devel \
    libcap-devel openssl-devel libarchive-devel bzip2-devel liblzma-devel \
    liblz4-devel ncurses-devel libseccomp-devel
```

The from-source bootstrap compiles glibc, binutils and gcc with these. That includes the libraries they compile against (the `-devel` packages), not just the tools.

## 6. The trees

Inside `x86`, as `dev`, with an SSH key GitHub accepts in `~/.ssh`:

```
mkdir -p ~/wignix/x86_64 ~/wignix/i586 && cd ~/wignix/x86_64
for r in packages mklive installer menubar windowmaker record utilities; do
    git clone -b x86_64 git@github.com:ndhingra99/wignix-$r.git; done
cd ~/wignix/i586
for r in packages mklive kernel dmenu dwm st slstatus sylpheed remote-desktop utilities; do
    git clone -b i586 git@github.com:ndhingra99/wignix-$r.git; done
cd ~/wignix && git clone -b x86_64 git@github.com:ndhingra99/wignix-website.git
```

Only `wignix-packages` and `wignix-mklive` are needed to build each tree. The others are the sources some packages are made from (`--depth 1` is enough for `wignix-kernel`).

## 7. The x86_64 build chroot, from source

```
cd ~/wignix/x86_64/wignix-mklive && mkdir -p logs
./bootstrap-chroot.sh > logs/bootstrap-chroot.log 2>&1
```

1. `xbps-src bootstrap` builds base-chroot with the userland's own compiler.
2. `rebuild-chroot.sh` rebuilds all of it inside that chroot for x86-64-v2, then recreates the chroot from the result.

It takes about 13 hours under Rosetta, and it is resumable. Check: `cat ../wignix-packages/masterdir-x86_64/.xbps_chroot_init` says `x86_64`.

## 8. The patched xbps, where Rosetta runs it

**A Rosetta bug:** after a successful `stat(2)`, a `stat` that fails with ENOENT still writes the previous result into the caller's buffer. xbps reads that as the size of a partial download and asks the server to resume beyond the end of the file: "Requested Range Not Satisfiable". No remote repository can be synced.

**The fix:** WigNix's xbps (0.60.7_8 or later, `srcpkgs/xbps/patches/0002-stat-buffer-on-enoent.patch`) zeroes the buffer. Build it, then put it everywhere Rosetta runs xbps:

```
cd ~/wignix/x86_64/wignix-packages && ./xbps-src -A x86_64 pkg xbps
R=~/wignix/x86_64/wignix-packages/hostdir/binpkgs/x86_64
sudo x86 xbps-install -y --repository=$R -u xbps libxbps                      # the userland
x86 env XBPS_ARCH=x86_64 xbps-install -y -r masterdir-x86_64 --repository=$R -u xbps libxbps
```

Every other build root is made from WigNix's own packages (step 10), so it gets this xbps with base-chroot.

## 9. Keys (not in git)

| file | what |
|---|---|
| `x86_64/wignix-mklive/keys/wignix-privkey.pem` and its `.plist` | the x86_64 repository key; the discs and installed machines trust it |
| `x86_64/wignix-packages/hostdir/keys/module-signing.pem` | the key the three kernels sign their modules with |
| `i586/wignix-mklive/keys/wignix-i586-privkey.pem` and its `.plist` | the i586 repository key |

Copy them from the previous build machine, readable only by `dev` (`chmod 600`).
- **Without `module-signing.pem`** the kernel builds stop.
- **Without a repository key,** `publish-repo.sh` creates a new one, which installed machines do not trust.

## 10. The i586 build root and the 32-bit chroot

```
~/wignix/i586/wignix-mklive/host-bootstrap.sh       # i586 cross-builds from an x86_64 root
~/wignix/x86_64/wignix-mklive/i686-bootstrap.sh     # the 32-bit set (multilib) builds in an i686 root
```

Both come from WigNix's own packages, not Void's:
- **`host-bootstrap.sh`** links `base-chroot` and everything it needs from the x86_64 tree's repository into the i586 tree's, and installs the root from there.
- **`i686-bootstrap.sh`** cross-builds `base-chroot` for i686 from x86_64, with a cross toolchain also built here, and installs the root from that.

The i686 root runs under qemu-user. Neither script runs again once its root exists; `mac/i586-first.sh` and the multilib scripts call them.

Check that 32-bit code runs: in `./xbps-src -A i686 chroot`, `bash -c 'echo $((6*7))'` prints 42.

## 11. Everything, in order

```
wignix start
```

`mac/build-chain.sh` runs the steps of the VM's role; with role `all`:

1. **`i586-first.sh`:** the i586 cross toolchain and glibc, then a fresh i586 build root (`host-bootstrap.sh --fresh`).
2. **The rest:**
   1. x86_64 `build-all.sh`: the three kernels and their modules, the machine packages, `pkglist.txt`, `pkglist-build.txt`, the browsers;
   2. the 32-bit set (`build-multilib-missing.sh`);
   3. the i586 closure (`build-closure.sh`), `pkglist.txt` and `pkglist-build.txt`;
   4. the discs: `build-iso.sh sandy`, `ivy` and `tiger`;
   5. the i586 image (`mkimg.sh`).

Every step only builds what is missing, so a rerun resumes. `~/wignix/chain.log` records when each step starts and ends; each step logs to its tree's `logs/`.

These are expected and not failures:
- "Could not find package cross-…": the cross toolchain is then built.
- "… not found … building from source": a dependency missing from the local repository is built from this tree's sources (there is no remote repository to fetch it from).

## Self-sustaining, and nothing from Void

Each repository is published with everything a WigNix machine needs to rebuild all of it:

- **What gets published:** `pkglist.txt` (and, for x86_64, each machine's packages), plus `pkglist-build.txt`. The latter is every build and runtime dependency of all of that, and theirs, as a native build evaluates them, including `base-chroot`.
- **The sources:** in each repository's `source/` folder.
- **Keeping the list current:** `build-deps.sh` in each tree's `wignix-mklive` writes `pkglist-build.txt`. Run it again after changing a package list or a template's dependencies, and commit the result.

A machine installed from a WigNix repository can then build any of its packages: `xbps-src bootstrap` with its own compiler, then any package. For an i586 machine that is technically complete; it would be far too slow in practice for the big toolchains.

No binary package comes from Void:
- `etc/xbps.d/repos-remote*.conf` lists no repository in either tree;
- `host-bootstrap.sh` and `i686-bootstrap.sh` make the other roots from WigNix packages;
- a dependency missing locally is built from source.

What is still upstream:
1. **The very first compiler.** The x86_64 bootstrap (step 7) is built by the userland in `/x86`, which is Void's (step 4); everything after that is built by WigNix's own toolchain. To close that loop too, once a build is done, make a new userland the same way from WigNix's repository: steps 4 and 5 with `-R /home/dev/wignix/x86_64/wignix-packages/hostdir/binpkgs/x86_64` (and its `bootstrap/` and `nonfree/`) in place of Void's URL, into a new directory, then swap it for `/x86`.
2. **Source tarballs.** These come from each project's own site; Void's source mirror (`XBPS_DISTFILES_FALLBACK` in `etc/conf`) is only the fallback when a site has dropped a file. WigNix publishes every source it builds with in each repository's `source/`.

## 12. The media

| file | for |
|---|---|
| `x86_64/wignix-mklive/iso/wignix-sandy-<date>.iso` | ThinkPad W520 |
| `x86_64/wignix-mklive/iso/wignix-ivy-<date>.iso` | Mac Pro 6,1 |
| `x86_64/wignix-mklive/iso/wignix-tiger-<date>.iso` | ThinkPad X1 Nano |
| `i586/wignix-mklive/out/wignix-i586-<date>.img` | ThinkPad 770 |

- **The three discs install from `ssh://repo@wignix.net/x86_64`.** Each carries its machine's own kernel, and the installer picks the machine package by DMI.
- **The i586 image installs from `ssh://repo@wignix.net/i586`.**

## 13. The server (once)

`/srv/wignix/x86_64` and `/srv/wignix/i586` must exist, owned by `publish`. `wignix-website/server/setup.sh` creates them: on the server, as root, run `./setup.sh publisher.pub` with the public half of `dev`'s SSH key. That same key logs in as `publish` (the repositories) and as `root` (the web pages).

## 14. Publish (inside `x86`, every tree committed)

```
cd ~/wignix/x86_64/wignix-mklive && ./publish-repo.sh     # ssh://repo@wignix.net/x86_64
cd ~/wignix/i586/wignix-mklive && ./publish-repo.sh       # ssh://repo@wignix.net/i586
cd ~/wignix/wignix-website && ./deploy.sh \
    -s ~/wignix/x86_64/wignix-mklive/iso/wignix-sandy-<date>.iso \
    -v ~/wignix/x86_64/wignix-mklive/iso/wignix-ivy-<date>.iso \
    -t ~/wignix/x86_64/wignix-mklive/iso/wignix-tiger-<date>.iso \
    -i ~/wignix/i586/wignix-mklive/out/wignix-i586-<date>.img
```

- **`publish-repo.sh`:** signs a staged copy of each repository with its corresponding source and uploads it. It refuses a tree with uncommitted changes.
- **`deploy.sh`:** points the page's download links at the four files and uploads the page, the media and their checksums.

## If something fails here (and not on a real x86_64 machine)

| symptom | cause and fix |
|---|---|
| "Requested Range Not Satisfiable" | an x86_64 root has Void's unpatched xbps; step 8 |
| "rosetta error: Unable to open /proc/self/exe" | the program ran without `/proc`; use `x86`, which mounts it |
| "unshare: Operation not permitted" | you are in a chroot, not in `x86` |
| xbps-create: "Can't translate pathname" | no UTF-8 locale; `x86` sets `LANG=C.UTF-8`; elsewhere export it |
| nothing x86_64 runs after a reboot | `cat /proc/sys/fs/binfmt_misc/rosetta`; if missing, `sh /etc/rc.local`, and check UTM still has Rosetta enabled |
| a configure check or a missing header in the bootstrap | a host tool or `-devel` package missing from step 5 |
| a package fails only here | maybe Rosetta (JIT-heavy build steps: Java, LuaJIT, Node); build that one package on an x86_64 machine and copy the `.xbps` into `hostdir/binpkgs/x86_64` |
