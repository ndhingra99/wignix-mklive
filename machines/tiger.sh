# ThinkPad X1 Nano Gen 1: i7-1180G7 (Tiger Lake), Iris Xe.
NAME="ThinkPad X1 Nano"
KERNEL=linux-tiger
MACHINE_PKG=x1nano-modifications
MODULES=""
PKGS="tiger-sysctl linux-firmware-intel sof-firmware alsa-ucm-conf alsa-tools
 intel-media-driver mesa-vulkan-intel mesa-vulkan-intel-32bit msr-tools
 tlp wmbattery wmbatteries"
LIVE_CMDLINE=""
# QEMU's software CPU has no AVX-512; its fullest model is the closest it gets.
QEMU_CPU=max
