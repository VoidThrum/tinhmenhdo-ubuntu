#!/bin/sh
# Integration test for debian/postinst, prerm and postrm.
# Checks are passed as strings and evaluated later, so single quotes are intended.
# shellcheck disable=SC2016,SC2034,SC2317,SC2329
# Run as root inside a disposable Ubuntu container:
#   docker run --rm -v "$PWD:/src" -w /src ubuntu:24.04 \
#     tests/maintainer-scripts.sh ./pkg.deb [./transitional.deb ./old-1.0.15.deb ./old-1.0.14.deb]
# The optional debs test the upgrade from the old tinhmenhdo-ubuntu name.
set -eu

deb=${1:?usage: $0 PACKAGE.deb [TRANSITIONAL.deb OLD-1.0.15.deb OLD-1.0.14.deb]}
transitional=${2:-}
old15=${3:-}
old14=${4:-}
pkg=ubuntu-pure-gnome-tinhmenhdo
fail=0
check() {
    if eval "$2"; then
        echo "ok   - $1"
    else
        echo "FAIL - $1"
        fail=1
    fi
}
shell_of() { getent passwd "$1" | cut -d: -f7; }
blocks() { grep -c '^# >>> tinhmenhdo-ubuntu zsh configuration >>>$' "$1" || true; }
skip_omz() {
    # Avoid cloning Oh My Zsh from the network in tests.
    install -d -o "$1" -g "$1" "/home/$1/.oh-my-zsh"
    install -o "$1" -g "$1" -m 0644 /dev/null "/home/$1/.oh-my-zsh/oh-my-zsh.sh"
}

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq zsh git ca-certificates adduser passwd >/dev/null

orig_useradd=$(useradd -D | sed -n 's/^SHELL=//p')
orig_dshell=$(grep -m1 -E '^#?DSHELL=' /etc/adduser.conf || true)

useradd -m -s /bin/bash alice      # existing .zshrc
printf 'echo alice\n' > /home/alice/.zshrc
chown alice:alice /home/alice/.zshrc
useradd -m -s /usr/bin/zsh bob     # already chose zsh
useradd -m -s /bin/bash carol      # symlinked dotfiles
install -d -o carol -g carol /home/carol/dotfiles
printf 'echo carol\n' > /home/carol/dotfiles/zshrc
ln -s dotfiles/zshrc /home/carol/.zshrc
chown -h carol:carol /home/carol/.zshrc /home/carol/dotfiles/zshrc
useradd -m -s /bin/sh dave         # no .zshrc
for u in alice bob carol dave; do skip_omz "$u"; done

echo "# install"
dpkg -i --force-depends "$deb" >/dev/null 2>&1 || dpkg -i --force-depends "$deb"
check "alice switched to zsh" '[ "$(shell_of alice)" = /usr/bin/zsh ]'
check "dave switched to zsh" '[ "$(shell_of dave)" = /usr/bin/zsh ]'
check "carol switched to zsh" '[ "$(shell_of carol)" = /usr/bin/zsh ]'
check "alice .zshrc has one block" '[ "$(blocks /home/alice/.zshrc)" = 1 ]'
check "alice .zshrc keeps content" 'grep -qx "echo alice" /home/alice/.zshrc'
check "alice .zshrc still owned by alice" '[ "$(stat -c %U /home/alice/.zshrc)" = alice ]'
check "carol .zshrc still a symlink" '[ -L /home/carol/.zshrc ]'
check "carol dotfile untouched" '[ "$(cat /home/carol/dotfiles/zshrc)" = "echo carol" ]'
check "dave .zshrc is package copy" 'cmp -s /home/dave/.zshrc /usr/share/tinhmenhdo-ubuntu/tinhmenhdo.zshrc'
check "skel .zshrc is a file" '[ -f /etc/skel/.zshrc ] && [ ! -L /etc/skel/.zshrc ]'
check "useradd default is zsh" 'useradd -D | grep -qx SHELL=/usr/bin/zsh'
check "adduser DSHELL is zsh" 'grep -qx DSHELL=/usr/bin/zsh /etc/adduser.conf'
check "APT pin covers snapd-xdg-open" 'grep -q "snapd-xdg-open" /etc/apt/preferences.d/tinhmenhdo-ubuntu.pref'
check "APT pin covers boot-managed-by-snapd" 'grep -q "boot-managed-by-snapd" /etc/apt/preferences.d/tinhmenhdo-ubuntu.pref'

echo "# reinstall"
dpkg -i --force-depends "$deb" >/dev/null 2>&1
check "alice .zshrc still one block" '[ "$(blocks /home/alice/.zshrc)" = 1 ]'
check "dave .zshrc gets no block" '[ "$(blocks /home/dave/.zshrc)" = 0 ]'
check "upgrade keeps alice on zsh" '[ "$(shell_of alice)" = /usr/bin/zsh ]'
check "upgrade keeps recorded state" 'grep -qx alice:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'

echo "# failed removal (prerm remove, then postinst abort-remove)"
/var/lib/dpkg/info/$pkg.prerm remove
check "prerm remove restores alice" '[ "$(shell_of alice)" = /bin/bash ]'
/var/lib/dpkg/info/$pkg.postinst abort-remove >/dev/null 2>&1
check "abort-remove puts alice back on zsh" '[ "$(shell_of alice)" = /usr/bin/zsh ]'
check "abort-remove restores zsh default" 'useradd -D | grep -qx SHELL=/usr/bin/zsh'
check "abort-remove keeps alice record" 'grep -qx alice:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'

useradd -m erin                    # created while package installed
check "new user gets zsh" '[ "$(shell_of erin)" = /usr/bin/zsh ]'

echo "# remove"
dpkg -r --force-depends $pkg >/dev/null 2>&1
check "alice restored to bash" '[ "$(shell_of alice)" = /bin/bash ]'
check "dave restored to sh" '[ "$(shell_of dave)" = /bin/sh ]'
check "carol restored to bash" '[ "$(shell_of carol)" = /bin/bash ]'
check "bob keeps zsh" '[ "$(shell_of bob)" = /usr/bin/zsh ]'
check "erin moved off zsh" '[ "$(shell_of erin)" = /bin/bash ]'
check "useradd default restored" '[ "$(useradd -D | sed -n "s/^SHELL=//p")" = "$orig_useradd" ]'
check "adduser DSHELL restored" '[ "$(grep -m1 -E "^#?DSHELL=" /etc/adduser.conf || true)" = "$orig_dshell" ]'

echo "# legacy upgrade (state missing, from 1.0.14)"
dpkg -i --force-depends "$deb" >/dev/null 2>&1
rm -rf /var/lib/tinhmenhdo-ubuntu
usermod -s /usr/bin/zsh bob
/var/lib/dpkg/info/$pkg.postinst configure 1.0.14 >/dev/null 2>&1
check "legacy records bash for bob" 'grep -qx bob:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'
dpkg -r --force-depends $pkg >/dev/null 2>&1
check "legacy remove gives bob bash" '[ "$(shell_of bob)" = /bin/bash ]'
check "legacy remove restores DSHELL=/bin/bash" 'grep -qx DSHELL=/bin/bash /etc/adduser.conf'
check "legacy remove restores useradd /bin/sh" 'useradd -D | grep -qx SHELL=/bin/sh'

echo "# fresh install over zsh leftovers (old version purged)"
useradd -D -s /usr/bin/zsh
sed -i "s|^#\?DSHELL=.*|DSHELL=/usr/bin/zsh|" /etc/adduser.conf
dpkg -i --force-depends "$deb" >/dev/null 2>&1
dpkg -r --force-depends $pkg >/dev/null 2>&1
check "leftover useradd zsh not kept" 'useradd -D | grep -qx SHELL=/bin/sh'
check "leftover DSHELL zsh not kept" 'grep -qx DSHELL=/bin/bash /etc/adduser.conf'
check "remove clears state" '[ ! -e /var/lib/tinhmenhdo-ubuntu/shells ]'

echo "# purge"
dpkg -i --force-depends "$deb" >/dev/null 2>&1
dpkg -P --force-depends $pkg >/dev/null 2>&1
check "purge removes state" '[ ! -e /var/lib/tinhmenhdo-ubuntu ]'

if [ -n "$transitional" ] && [ -n "$old15" ]; then
    echo "# rename upgrade from tinhmenhdo-ubuntu 1.0.15"
    usermod -s /usr/bin/zsh bob
    dpkg -i --force-depends "$old15" >/dev/null 2>&1
    dpkg -i --force-depends --force-confdef --force-confold "$transitional" "$deb" >/dev/null 2>&1 \
        || dpkg -i --force-depends --force-confdef --force-confold "$transitional" "$deb"
    check "new package installed" '[ "$(dpkg-query -W -f="\${Status}" $pkg)" = "install ok installed" ]'
    check "old name is now transitional" '[ "$(dpkg-query -W -f="\${Version}" tinhmenhdo-ubuntu)" = "$(dpkg-deb -f "$deb" Version)" ]'
    check "APT pin still present" '[ -f /etc/apt/preferences.d/tinhmenhdo-ubuntu.pref ]'
    check "skel .zshrc still present" '[ -f /etc/skel/.zshrc ]'
    check "pin owned by new package" '[ "$(dpkg -S /etc/apt/preferences.d/tinhmenhdo-ubuntu.pref | cut -d: -f1)" = $pkg ]'
    check "1.0.15 record for alice kept" 'grep -qx alice:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'
    check "1.0.15 keep record for bob kept" 'grep -qx bob:keep /var/lib/tinhmenhdo-ubuntu/shells'
    dpkg -r tinhmenhdo-ubuntu >/dev/null 2>&1
    check "removing transitional keeps alice on zsh" '[ "$(shell_of alice)" = /usr/bin/zsh ]'
    dpkg -r --force-depends $pkg >/dev/null 2>&1
    check "rename upgrade: alice restored to bash" '[ "$(shell_of alice)" = /bin/bash ]'
    check "rename upgrade: bob keeps zsh" '[ "$(shell_of bob)" = /usr/bin/zsh ]'
    dpkg -P --force-depends $pkg >/dev/null 2>&1
fi

if [ -n "$transitional" ] && [ -n "$old14" ]; then
    echo "# rename upgrade from tinhmenhdo-ubuntu 1.0.14 (no recorded state)"
    usermod -s /usr/bin/zsh bob
    dpkg -i --force-depends "$old14" >/dev/null 2>&1
    check "1.0.14 recorded nothing" '[ ! -e /var/lib/tinhmenhdo-ubuntu/shells ]'
    dpkg -i --force-depends --force-confdef --force-confold "$transitional" "$deb" >/dev/null 2>&1
    check "legacy rename records bash for alice" 'grep -qx alice:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'
    check "legacy rename records bash for bob" 'grep -qx bob:/bin/bash /var/lib/tinhmenhdo-ubuntu/shells'
    check "rename marker consumed" '[ ! -e /var/lib/tinhmenhdo-ubuntu/renamed-from ]'
    dpkg -r --force-depends tinhmenhdo-ubuntu $pkg >/dev/null 2>&1
    check "legacy rename: alice back on bash" '[ "$(shell_of alice)" = /bin/bash ]'
    check "legacy rename: useradd default restored" 'useradd -D | grep -qx SHELL=/bin/sh'
fi

exit "$fail"
