# Mac Pro 6,1 (2013): Xeon E5 v2 (Ivy Bridge-EP), FirePro D300/D500/D700.
NAME="Mac Pro 6,1"
KERNEL=linux-ivy
MACHINE_PKG=macpro2013-modifications
MODULES="broadcom-wl apfs-modules"
PKGS="ivy-sysctl broadcom-wl apfs-modules linux-firmware-amd msr-tools
 mesa-ati-dri mesa-vulkan-radeon mesa-vulkan-radeon-32bit memtest_vulkan amdgpu_top"
# The kernel carries its command line (intel_iommu=off amdgpu.gpu_recovery=1 reboot=pci).
LIVE_CMDLINE=""
QEMU_CPU=IvyBridge
