#!/bin/bash
###############################################################################
# applock - i-lock ang SSH accounts sa payload na may secret X-Pass key.
# May SARILING key ang bawat account/reseller (/etc/vpnlock.d/<name>.key), kaya
# kapag may na-leak, ang key lang na iyon ang buburahin mo.
#
#   applock on                 i-on ang lock (gagawa ng key na "default" kung wala pa)
#   applock off                i-off ang lock at burahin ang lahat ng key
#   applock status             ON o OFF, at ilang key
#   applock add <name>         gumawa ng bagong key para sa isang account/reseller
#   applock del <name>         burahin ang key na iyon (hindi na gagana ang config na gumagamit nito)
#   applock rekey <name>       palitan ang key ng isang account (kapag na-leak)
#   applock list               ipakita ang lahat ng key
#   applock log [n]            sino ang gumamit ng key (huling n na linya, default 30)
#
# Ang add / del / rekey ay umiiral sa loob ng ~2 segundo, walang restart.
# Ang naka-connect na ay mananatili hanggang mag-disconnect.
###############################################################################
DIR=/etc/vpnlock.d
CONF=/etc/ssh/sshd_config
BEGIN="# >>> applock"
END="# <<< applock"

[ "$(id -u)" = 0 ] || { echo "Run as root"; exit 1; }

newkey() { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n'; }
valid_name() { [[ "$1" =~ ^[A-Za-z0-9_-]{1,32}$ ]]; }
count_keys() { ls "$DIR"/*.key 2>/dev/null | wc -l; }
sshd_locked() { grep -q "^$BEGIN" "$CONF" 2>/dev/null; }
is_on() { [ "$(count_keys)" -gt 0 ] && sshd_locked; }

mkkey() {   # $1 = name
    mkdir -p "$DIR" && chmod 700 "$DIR"
    ( umask 077; newkey > "$DIR/$1.key" )
}

show_keys() {
    local f n
    for f in "$DIR"/*.key; do
        [ -e "$f" ] || continue
        n="$(basename "$f" .key)"
        printf '  %-16s X-Pass: %s[crlf]\n' "$n" "$(cat "$f")"
    done
}

# SSH daemon: mula sa labas, admin lang ang makaka-login; ang VPN accounts ay sa local proxy lang
write_sshd() {   # $1 = on|off
    cp -p "$CONF" "$CONF.applock.bak"
    sed -i "/^$BEGIN/,/^$END/d" "$CONF"
    if [ "$1" = on ]; then
        local admins="root"
        [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != root ] && admins="root $SUDO_USER"
        printf '%s\n' "$BEGIN" "Match Address *,!127.0.0.0/8,!::1" "    AllowUsers $admins" "Match all" "$END" >> "$CONF"
    fi
    if ! sshd -t; then
        cp -p "$CONF.applock.bak" "$CONF"
        echo "[x] sshd config error - ibinalik ang dati, walang binago sa SSH"
        return 1
    fi
    systemctl reload ssh 2>/dev/null || systemctl restart ssh
}

need_on() {
    is_on || { echo "[x] OFF ang applock. I-run muna: applock on"; exit 1; }
}

case "$1" in
on)
    # huwag mag-lock kung hindi pa kaya ng naka-install na proxy ang key folder
    for b in /usr/local/bin/gomux /usr/local/bin/ws-stunnel /usr/local/bin/ws-dropbear; do
        grep -qa "/etc/vpnlock.d" "$b" 2>/dev/null || {
            echo "[x] Luma pa ang $b - i-run muna: sshonly-update (o ang bagong ins-gomux.sh at insshws.sh)"; exit 1; }
    done
    write_sshd on || exit 1
    [ "$(count_keys)" -gt 0 ] || mkkey default
    echo "[ON] Idagdag ito sa payload ng NAKA-LOCK na config (isang key kada account):"
    show_keys
    dns=$(systemctl list-units --type=service --state=running --plain --no-legend 2>/dev/null \
          | awk '{print $1}' | grep -Ei 'slipstream|vaydns|soar')
    if [ -n "$dns" ]; then
        echo "[!] May DNS tunnel na tumatakbo. Kung papunta ito sa SSH, LUSOT ito sa lock:"
        echo "$dns"
    fi
    ;;
off)
    write_sshd off || exit 1
    rm -rf "$DIR"
    echo "[OFF] Bukas na ulit ang lahat"
    ;;
status)
    if is_on; then
        echo "ON  - $(count_keys) key: $(ls "$DIR"/*.key | xargs -n1 basename | sed 's/\.key$//' | tr '\n' ' ')"
    elif [ "$(count_keys)" -gt 0 ] || sshd_locked; then
        echo "HINDI BUO - key: $(count_keys), sshd lock: $(sshd_locked && echo oo || echo hindi). I-run: applock on"
    else
        echo "OFF"
    fi
    ;;
add)
    need_on
    valid_name "$2" || { echo "Gamitin: applock add <name>   (letra, numero, - at _ lang, hanggang 32)"; exit 1; }
    [ -e "$DIR/$2.key" ] && { echo "[x] May key na ang '$2'. Para palitan: applock rekey $2"; exit 1; }
    mkkey "$2" || { echo "[x] Hindi nagawa ang key"; exit 1; }
    echo "[+] Bagong key para sa $2:"
    echo "     X-Pass: $(cat "$DIR/$2.key")[crlf]"
    ;;
rekey)
    need_on
    valid_name "$2" && [ -e "$DIR/$2.key" ] || { echo "[x] Walang key na '$2'. Tingnan: applock list"; exit 1; }
    mkkey "$2" || { echo "[x] Hindi nagawa ang key"; exit 1; }
    echo "[~] Bagong key para sa $2 (hindi na gagana ang luma):"
    echo "     X-Pass: $(cat "$DIR/$2.key")[crlf]"
    ;;
del)
    need_on
    valid_name "$2" && [ -e "$DIR/$2.key" ] || { echo "[x] Walang key na '$2'. Tingnan: applock list"; exit 1; }
    if [ "$(count_keys)" -le 1 ]; then
        echo "[x] Ito ang huling key. Kung gusto mong alisin ang lock: applock off"; exit 1
    fi
    rm -f "$DIR/$2.key"
    echo "[-] Binura ang key ng $2. Hindi na makakakonekta ang config na gumagamit nito (sa loob ng ~2 segundo)."
    ;;
list)
    [ "$(count_keys)" -gt 0 ] || { echo "Walang key. (applock on)"; exit 0; }
    show_keys
    ;;
log)
    journalctl -u ws-stunnel -u ws-dropbear --no-pager -o cat 2>/dev/null | grep 'applock:' | tail -n "${2:-30}"
    ;;
*)
    echo "Gamitin: applock on | off | status | add <name> | del <name> | rekey <name> | list | log [n]"
    ;;
esac
