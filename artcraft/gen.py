#!/usr/bin/env python3
"""Writes the ArtCraft suite templates into ../../wignix-packages/srcpkgs.
Edit the APPS rows (version, sha256) and FONTS/FONTS_SHA, then run it; the
templates are never edited by hand.
One row per app: name, version, repo, sha256, features, man, mime, thumb,
extra makedepends, extra depends, description."""
import os, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'wignix-packages', 'srcpkgs')
FONTS = 'c1db6d1a8ed772191241c3d185e2104be84d8691'
FONTS_SHA = 'f1b03166ebf06e3ff0adcbdd53d343bee9e560423eb17ac1273fab9bff92eef9'
BASE_MK = 'libxkbcommon-devel wayland-devel fontconfig-devel pipewire-devel\n libdrm-devel libgbm-devel'
APPS = [
 # name, version, repo, sha256, features, man, mime, thumb, mk, dep, desc
 ('cadcraft','0.20.1','cadcraft','9956ef16e0670339db148d60975ebab2c10b394ee566ead11b29fd614e788144','',1,1,0,'','','Computer-aided design and drafting in pure Rust (ArtCraft suite)'),
 ('craft-anything','0.6.1','craft-anything','c9130a8dfbc03aa53a00a34d9911bc2de42e281f63c7b877b7be273440006b4e','',0,0,0,'dbus-devel','','Explore how any software works and craft your own (ArtCraft suite)'),
 ('deckcraft','0.18.1','deckcraft','df8827f38677020445a68d5fd5779adfdb74dd72b127c3d06ba7dff60fbfa738','',0,1,0,'alsa-lib-devel','','Presentations and slide shows in pure Rust (ArtCraft suite)'),
 ('designcraft','0.20.1','designcraft','6c422a7bb8db1ac8acec20586483231944e174f093532a26e66e3cffd5317b31','',0,1,1,'','','Page layout and publishing editor in pure Rust (ArtCraft suite)'),
 ('effectcraft','0.24.1','effectcraft','f913a744eb29e1fe411ad6c806178513ee5afba2c59a89872dfdfc4ecfc44358','',0,1,0,'alsa-lib-devel','','Motion graphics and compositing in pure Rust (ArtCraft suite)'),
 ('figcraft','0.18.1','figcraft','809f52ffc049bfc05e3a297c8794a789199d4548ada5113048e235a3bfea4efb','',0,1,0,'','','Interface design and prototyping in pure Rust (ArtCraft suite)'),
 ('filmcraft','0.20.1','filmcraft','1f442d91aa31858ddd4dec9817a466e76c6dafb47f3e402f0f8b6be467c53fe4','',0,1,0,'alsa-lib-devel gtk+3-devel','','Nonlinear video editor in pure Rust (ArtCraft suite)'),
 ('gridcraft','0.19.1','gridcraft','4adb7b981de97f31c61e5be67ac7b2bcd84e2559647b5c8c39561bbcce199c5e','',0,1,0,'','','Spreadsheets and data analysis in pure Rust (ArtCraft suite)'),
 ('lightcraft','0.21.1','lightcraft','d635ea3de98b299686511b5663f6bd978353e0f491dcdbfe4b6f34267366e5e1','--features lightcraft/heif,lightcraft-cli/heif',0,1,0,'','','Photo library and raw developer in pure Rust (ArtCraft suite)'),
 ('materialcraft','0.4.1','materialcraft','854f2e3b57a7d19ce62345a3d667b15d88308848cbd6f4e8912eff4e744b2e78','',0,1,0,'','','Node-based procedural material designer in pure Rust (ArtCraft suite)'),
 ('pdfcraft','0.22.0','pdfcraft','e9165e846d61fdd2fcc5f53c587178750b791f4b0fa6d57212b7e0adab20be7f','',0,1,0,'','','PDF reader and editor in pure Rust (ArtCraft suite)'),
 ('photocraft','0.23.1','photocraft','66786e5b1e88bff0a1f04ab5073be50faa7e65b3cdebcbd679e1837ff52a82c6','--features heif',1,1,0,'','','Open-source image editor in pure Rust (ArtCraft suite)'),
 ('soundcraft','0.20.1','soundcraft','f0ebdb92df0e25806ec7e4678e054e88f49dd4f2e0084d251dbac2c147ec4393','',1,1,0,'alsa-lib-devel','','Digital audio workstation in pure Rust (ArtCraft suite)'),
 ('texturecraft','0.6.1','texturecraft','b710a8b46d2f885ed20b2fe6a8154789dbba914a05f982cc7be28e3d1c33db34','',0,1,0,'','','3D texture painting in pure Rust (ArtCraft suite)'),
 ('vectorcraft','0.24.1','vectorcraft','529bbf6a3ee7349fef75c4d04a5db2dca78b6116d2fa42cf1caa5d95677f1292','',0,1,0,'','','Vector illustration in pure Rust (ArtCraft suite)'),
 ('wordcraft','0.18.1','wordcraft','55e6e6ca0e988a7ba320bef506e3910d2e2e5c1d1599a79571e144947438ab92','',0,1,0,'','','Word processor in pure Rust (ArtCraft suite)'),
 ('artcraft-launcher','0.19.2','craft-launcher','8eba378121d0f8805a113995fd915a95f9a7f58dfd71a74236c4df869e1cd919','',0,0,0,'gtk+3-devel libayatana-appindicator-devel','libayatana-appindicator','Launcher for the ArtCraft suite of crafting apps'),
]
HEAD = """# Template file for '{name}'
# ArtCraft suite (storytold). Fonts from craft-fonts are embedded at build time
# (CRAFT_FONTS_DIR); the pinned egui/winit/craft-libs forks come from Cargo.lock.
pkgname={name}
version={ver}
revision=1
"""
OPT = """nocross=yes

# Full-strength release build for the Sandy Bridge baseline: the arch profile
# already passes -C target-cpu=sandybridge; fat LTO and one codegen unit on top
# of the workspace's thin-LTO profile. panic stays unwind (the apps rely on it).
export CARGO_PROFILE_RELEASE_LTO=fat
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1
export CARGO_PROFILE_RELEASE_OPT_LEVEL=3
"""
for name,ver,repo,sha,feat,man,mime,thumb,mk,dep,desc in APPS:
    launcher = name == 'artcraft-launcher'
    bins = ['artcraft-launcher'] if launcher else [name, name+'-cli']
    t = HEAD.format(name=name, ver=ver)
    if not launcher:
        t += f"_fonts_commit={FONTS}\n"
    t += f"_app_id=ai.storyteller.{name}\n"
    if not launcher:
        t += f'build_wrksrc="{repo}-${{version}}"\n'
    t += "build_style=cargo\n"
    t += 'configure_args="' + ' '.join('-p '+b for b in bins) + (' '+feat if feat else '') + '"\n'
    t += 'hostmakedepends="pkg-config clang"\n'
    t += 'makedepends="' + BASE_MK + (' '+mk if mk else '') + '"\n'
    t += 'depends="vulkan-loader xdg-desktop-portal libxkbcommon libX11 libxcb libXcursor libXi libXrandr wayland' + (' '+dep if dep else '') + '"\n'
    t += f'short_desc="{desc}"\n'
    t += 'maintainer="Neel Dhingra <git@wignix.net>"\nlicense="MIT, Apache-2.0"\n'
    t += 'homepage="https://getartcraft.com/' + ('' if launcher else f'apps/{name}') + '"\n'
    t += f'distfiles="https://github.com/storytold/{repo}/archive/refs/tags/v${{version}}.tar.gz>${{pkgname}}-${{version}}.tar.gz'
    if launcher:
        t += f'"\nchecksum={sha}\n'
    else:
        t += f'\n https://github.com/storytold/craft-fonts/archive/${{_fonts_commit}}.tar.gz>craft-fonts-${{_fonts_commit}}.tar.gz"\n'
        t += f'checksum="{sha}\n {FONTS_SHA}"\n'
    t += OPT
    if not launcher:
        t += 'export CRAFT_FONTS_REQUIRED=1\n\npre_build() {\n\texport CRAFT_FONTS_DIR="${wrksrc}/craft-fonts-${_fonts_commit}"\n}\n'
    if man:
        t += f'\npost_build() {{\n\tcargo build --release --locked --target ${{RUST_TARGET}} \\\n\t\t-p {name}-cli {feat + " " if feat else ""}--example man-and-completions\n}}\n'
    t += '\ndo_install() {\n\tlocal bin=target/${RUST_TARGET}/release\n'
    for b in bins:
        t += f'\tvbin ${{bin}}/{b}\n'
    t += '\tvinstall packaging/linux/${_app_id}.desktop 644 usr/share/applications\n'
    if mime:
        t += '\tvinstall packaging/linux/${_app_id}.mime.xml 644 usr/share/mime/packages ${_app_id}.xml\n'
    if thumb:
        t += '\tvinstall packaging/linux/${_app_id}.thumbnailer 644 usr/share/thumbnailers\n'
    t += ('\tvmkdir usr/share/metainfo\n'
          '\tsed -e "s/@VERSION@/${version}/g" -e "s/@DATE@/$(date -u +%Y-%m-%d)/g" \\\n'
          '\t\tpackaging/linux/${_app_id}.metainfo.xml.in \\\n'
          '\t\t> ${DESTDIR}/usr/share/metainfo/${_app_id}.metainfo.xml\n'
          '\tvmkdir usr/share/icons\n\tvcopy assets/app-icon/hicolor usr/share/icons\n')
    if man:
        t += (f'\t${{bin}}/examples/man-and-completions cli-docs\n'
              f'\tvman cli-docs/{name}-cli.1\n'
              f'\tvcompletion cli-docs/{name}-cli.bash bash {name}-cli\n'
              f'\tvcompletion cli-docs/_{name}-cli zsh {name}-cli\n'
              f'\tvcompletion cli-docs/{name}-cli.fish fish {name}-cli\n')
    t += ('\tvlicense LICENSE-MIT\n\tvlicense LICENSE-APACHE\n\tvdoc README.md\n'
          '\tlocal f\n\tfor f in NOTICE ATTRIBUTION.md LICENSES.toml; do\n\t\tif [ -f $f ]; then\n\t\t\tvdoc $f\n\t\tfi\n\tdone\n}\n')
    d = os.path.join(ROOT, name); os.makedirs(d, exist_ok=True)
    if name == 'photocraft' and '--keep-photocraft' in sys.argv:
        continue
    open(os.path.join(d, 'template'), 'w').write(t)
    print('wrote', name)
