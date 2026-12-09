# pitc additions on top of the Rocky Linux openldap spec (EL9 + EL10).
#
# Based on the Rocky r10s spec for EL9 and EL10. That spec has
# "%%bcond servers 0" (RHEL 10 does not ship slapd); we switch it on, so
# openldap-servers is built on both targets.
#
# The upstream spec is shipped inside the SRPM as Source9999 and included at
# the end of this preamble. Our build/install steps (pitc_build_post,
# pitc_install_post) run after upstream's whole %%build / %%install body --
# no text patching of the upstream spec:
#   rpm >= 4.20:  native %%build -a / %%install -a (end of file)
#   rpm <  4.20:  legacy __spec_build_post / __spec_install_post hooks
# EL9 (rpm 4.16) and EL10 (rpm 4.19) both use the legacy path.

# Our build sorts above the matching stock build: 1.el9 -> 1.el9.pitc
%global dist %{?dist}.pitc

# Deliberately not named *.spec: Copr imports the SRPM into dist-git, which
# requires exactly one .spec file in the package.
Source9999: openldap.upstream.inc

# Same as "rpmbuild --with servers": turns on upstream's %%bcond servers
%global _with_servers --with-servers

# argon2 module via the libsodium backend. libsodium comes from EPEL on
# EL9/EL10: needed in the build chroot (Copr epel-* chroots have it) and on
# every machine that installs openldap-argon2.
BuildRequires: libsodium-devel
# Upstream's own %%configure arguments are appended after these.
%global _configure ./configure --enable-argon2 --with-argon2=libsodium

# Contrib modules built on top of the main tree (%%define = expanded lazily,
# after upstream has set %%{version})
%global pitc_modules passwd/sha2 lastbind
%define pitc_ltver\
pitc_ltver="$(. ./openldap-%{version}/build/version.var && echo "${ol_api_current}:${ol_api_revision}:${ol_api_age}")"\
case "$pitc_ltver" in [0-9]*:[0-9]*:[0-9]*) ;; *) echo "pitc: cannot read LTVER from build/version.var ('$pitc_ltver')" >&2; exit 1 ;; esac\
%{nil}

%define pitc_build_post\
echo "pitc: building contrib modules"\
cd "%{_builddir}/%{?buildsubdir}"\
%{pitc_ltver}\
for m in %{pitc_modules}; do\
  %{make_build} -C "openldap-%{version}/contrib/slapd-modules/$m" prefix=%{_prefix} libexecdir=%{_libdir} LTVER="$pitc_ltver" OPT="%{optflags}" LDFLAGS="%{?build_ldflags}"\
done\
%{nil}

%define pitc_install_post\
echo "pitc: installing contrib modules"\
cd "%{_builddir}/%{?buildsubdir}"\
%{pitc_ltver}\
for m in %{pitc_modules}; do\
  %{make_install} -C "openldap-%{version}/contrib/slapd-modules/$m" prefix=%{_prefix} libexecdir=%{_libdir} LTVER="$pitc_ltver"\
done\
find %{buildroot}%{_libdir}/openldap -name '*.la' -delete\
for f in argon2 pw-sha2 lastbind; do\
  if ! ls %{buildroot}%{_libdir}/openldap/$f.so* >/dev/null 2>&1; then\
    echo "pitc: $f.so missing in %{_libdir}/openldap; found instead:" >&2\
    find %{buildroot} -name "$f*" >&2 || true\
    exit 1\
  fi\
done\
%{nil}

# rpm >= 4.20 can append to build scriptlets natively (%%build -a,
# %%install -a, see end of file). Older rpm (EL9: 4.16, EL10: 4.19) uses the
# legacy hook macros below. Unknown/old rpm falls back to the legacy path.
%global pitc_have_append %{lua:
local v = rpm.expand("%{rpmversion}")
if v:match("^[0-9]") and rpm.vercmp(v, "4.20") >= 0 then print(1) else print(0) end
}

%if ! %{pitc_have_append}
# ---- LEGACY (rpm < 4.20): delete this block once all targets have rpm >= 4.20
# Hook in front of rpm's own post steps. macrobody captures the raw default
# body, which is expanded lazily later, so debuginfo, brp-* scripts etc.
# keep working exactly as on the running rpm version.
%global pitc_orig_build_post %{macrobody:__spec_build_post}
%global pitc_orig_install_post %{macrobody:__spec_install_post}

%define __spec_build_post\
%{pitc_build_post}\
%{pitc_orig_build_post}

%define __spec_install_post\
%{pitc_install_post}\
%{pitc_orig_install_post}
# ---- end LEGACY
%endif

%include %{SOURCE9999}

%package argon2
Summary: Argon2 password hashing module for slapd
License: OLDAP-2.8
Requires: openldap-servers%{?_isa} = %{version}-%{release}

%description argon2
Argon2 password hashing module for the OpenLDAP server.

%package pw-sha2
Summary: SHA-2 password hashing module for slapd
License: OLDAP-2.8
Requires: openldap-servers%{?_isa} = %{version}-%{release}

%description pw-sha2
SHA-256/384/512 password hashing module (contrib) for the OpenLDAP server.

%package lastbind
Summary: lastbind overlay for slapd
License: OLDAP-2.8
Requires: openldap-servers%{?_isa} = %{version}-%{release}

%description lastbind
lastbind overlay (contrib) for the OpenLDAP server.

%files argon2
%{_libdir}/openldap/argon2.so*

%files pw-sha2
%{_libdir}/openldap/pw-sha2.so*

%files lastbind
%{_libdir}/openldap/lastbind.so*

%if %{pitc_have_append}
# ---- rpm >= 4.20: native append. When the LEGACY block above is removed,
# drop this %%if/%%endif pair and keep the two sections.
%build -a
%{pitc_build_post}

%install -a
%{pitc_install_post}
%endif
