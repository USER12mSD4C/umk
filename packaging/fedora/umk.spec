Name:           umk
Version:        2.0.0
Release:        1%{?dist}
Summary:        Simple build system
URL:            https://github.com/user12msd4c/umk

License:        MIT
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  wand2c
Requires:       /bin/sh

%description
umk is a simple build system. It reads a UMK file in the current
directory. It supports variables, pattern rules, commands, flags,
content hash caching, and parallel jobs.

%prep
%setup -q

%build
wand2c umk.w -o umk

%install
install -Dpm 0755 umk %{buildroot}%{_bindir}/umk
install -Dpm 0644 umk.1 %{buildroot}%{_mandir}/man1/umk.1

%check
sh tests/run.sh ./umk

%files
%license LICENSE
%doc README.md
%{_bindir}/umk
%{_mandir}/man1/umk.1*

%changelog
* Sat Nov 28 2026 user12msd4c - 2.0.0-1
- Rewritten in Wand.
