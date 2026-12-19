%set_verify_elf_method rpath=relaxed
%define PG_VER @pgver@
%define PG_NUM %(echo %PG_VER | grep -o '[0-9][0-9]' | head -1)
# 1C edition from p11 (postgresqlNN-1C): its libpq/ecpg packages are libpq5-NN-1C-devel
%define PG_1C %(echo %PG_VER | grep -q -- "-1C$" && echo "-1C" || :)
%define PG_PREFIX %([[ %PG_VER =~ "pro" ]] && echo "/opt/pgpro/1c-%PG_NUM" || echo "%_usr")
%define PG_LIB %([[ %PG_VER =~ "pro" ]] && echo "%PG_PREFIX/lib" || echo "%_libdir/pgsql")
%define PG_DATADIR %([[ %PG_VER =~ "pro" ]] && echo "%PG_PREFIX/share" || echo "%_datadir/pgsql")
%define PG_PRO %([[ %PG_VER =~ "pro" ]] && echo 1 || echo 0)
%define sname pgraft

Name:           %PG_VER-%sname
Summary:        Raft consensus extension for PostgreSQL %PG_VER
Version:        2.0
Release:        alt1
Packager:       antioff <nobody@altlinux.org>
License:        MIT
URL:            https://github.com/pgelephant/pgraft
Group:          Databases

Source0: %sname-%version.tar
Patch0: %sname-%version-%release.patch

BuildRequires:  golang
BuildRequires:  libjson-c-devel
BuildRequires:  %([ %PG_PRO -eq 1 ] && echo "%PG_VER-devel" || echo "%PG_VER-server-devel")

Requires:       %PG_VER-server

%description
pgraft is a PostgreSQL extension implementing Raft consensus for automatic
leader election, log replication, and split-brain prevention.

Features:
- Automatic leader election using Raft consensus
- Fast failover detection (2-second timeout)
- Split-brain prevention via quorum
- Key-value store with strong consistency
- Background worker for Raft processing
- Integration with pgbalancer for automatic failover

%prep
%setup -q -n %sname-%version
%autopatch -p1

%build
# offline build from src/vendor (refreshed by update.sh), system Go toolchain
export GOROOT=/usr/lib/golang GOFLAGS=-mod=vendor GOPROXY=off GOTOOLCHAIN=local CGO_ENABLED=1
export GOCACHE=$PWD/.gocache GOPATH=$PWD/.gopath
pushd src
go build -buildmode=c-shared -o pgraft_go.so pgraft_go.go
popd

make USE_PGXS=1 PG_CONFIG=%PG_PREFIX/bin/pg_config

%install
make DESTDIR=%buildroot USE_PGXS=1 PG_CONFIG=%PG_PREFIX/bin/pg_config install
install -d -m 700 %buildroot%_sharedstatedir/%sname

%files
%doc README.md
%PG_LIB/pgraft*.so
%PG_DATADIR/extension/pgraft*
%attr(700,postgres,postgres) %dir %_sharedstatedir/%sname

%changelog
* Sat Dec 19 2026 antioff <nobody@altlinux.org> 2.0-alt1
- v2.0 (adds pgraft--1.0--2.0.sql: ALTER EXTENSION pgraft UPDATE)

* Fri Dec 18 2026 antioff <nobody@altlinux.org> 1.0.0-alt2
- p11 only; offline Go build from vendor (GOPROXY=off, GOTOOLCHAIN=local)
- variants: postgresql17, postgresql18, postgresql18-1C, postgrespro-1c-18
- own only pgraft files, not the whole PostgreSQL lib/share dirs
- drop %%clean, %%post echo and manual library Requires

* Wed Feb 04 2026 antioff <nobody@altlinux.org> 1.0.0-alt1
- Initial

* Thu Oct 24 2024 pgElephant Team <team@pgelephant.org> - 1.0.0-1
- Initial release
- Raft consensus implementation
- Automatic leader election
- Fast failover (2s timeout)
- Integration with pgbalancer

