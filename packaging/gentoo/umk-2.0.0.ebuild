# Copyright 2026 UTMS Innovative Technologies
# Distributed under the terms of the MIT License

EAPI=8

DESCRIPTION="Simple build system with content hash caching"
HOMEPAGE="https://github.com/user12msd4c/umk"
SRC_URI="https://github.com/user12msd4c/umk/archive/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~x86 ~arm64"

BDEPEND="dev-lang/wand2c"

src_compile() {
    wand2c umk.w -o umk || die "Compilation failed"
}

src_install() {
    dobin umk
    doman umk.1
    dodoc README.md LICENSE
}

src_test() {
    sh tests/run.sh ./umk || die "Tests failed"
}
