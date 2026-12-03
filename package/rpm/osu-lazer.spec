# Repackages the prebuilt tree (nothing is compiled). Build from the unpacked tarball:
#   rpmbuild -bb --define "_topdir $HOME/rpmbuild-osu" --define "_srcdir $PWD/osu-lazer-sfos" osu-lazer-sfos/rpm/osu-lazer.spec
Name:       osu-lazer
Version:    2026.1117.0
Release:    4
Summary:    osu!lazer rhythm game (unofficial native Sailfish OS repack)
License:    MIT and CC-BY-NC-4.0 and Proprietary (BASS)
URL:        https://github.com/ppy/osu
ExclusiveArch: aarch64
# bundled runtime/native libs must not generate provides/requires
AutoReqProv: no
# Depend on library sonames, not package names: libEGL/libGLESv2 come from libhybris on
# Android-based ports and from Mesa elsewhere. ICU and OpenSSL are loaded by .NET at runtime by
# whatever version is installed, so they are required by package name instead of versioned soname.
Requires:   libEGL.so.1()(64bit)
Requires:   libGLESv2.so.2()(64bit)
Requires:   libwayland-client.so.0()(64bit)
Requires:   libwayland-egl.so.1()(64bit)
Requires:   libxkbcommon.so.0()(64bit)
Requires:   libpulse.so.0()(64bit)
Requires:   libasound.so.2()(64bit)
Requires:   libicu
Requires:   openssl-libs
%global debug_package %{nil}
%global _build_id_links none
%global __strip /bin/true
%global __os_install_post %{nil}

%description
Native aarch64 build of osu!lazer for Sailfish OS: arm64 .NET runtime, linux-arm64
native libraries and an osu.Framework patched for GLES and forced landscape rotation.

%install
mkdir -p %{buildroot}/opt/osu-lazer %{buildroot}%{_datadir}/applications
cp -a %{_srcdir}/app %{_srcdir}/dotnet %{_srcdir}/alsa %{_srcdir}/osu.sh %{_srcdir}/osu.png \
      %{_srcdir}/README.md %{_srcdir}/osu-framework-sailfish.patch %{buildroot}/opt/osu-lazer/
cat > %{buildroot}%{_datadir}/applications/osu-lazer.desktop <<EOF
[Desktop Entry]
Type=Application
Name=osu!
Comment=osu!lazer rhythm game
Icon=/opt/osu-lazer/osu.png
Exec=/opt/osu-lazer/osu.sh
X-Nemo-Application-Type=no-invoker
X-Nemo-Single-Instance=no

[X-Sailjail]
Sandboxing=Disabled
EOF

%files
/opt/osu-lazer
%{_datadir}/applications/osu-lazer.desktop
