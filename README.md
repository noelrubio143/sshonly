```
apt update && apt upgrade -y && reboot
```


#[Step Install]
```
apt update && apt install -y bzip2 gzip coreutils screen curl unzip && wget https://raw.githubusercontent.com/noelrubio143/sshonly/main/setup1.sh && chmod +x setup1.sh && sed -i -e 's/\r$//' setup1.sh && screen -S setup ./setup1.sh
```

#[Update - auto, kapag may bago o binago na file sa repo]
```
sshonly-update              # i-install ang bago at binagong file (ire-rebuild din ang gomux / ws proxy kung nabago ang source)
sshonly-update --dry-run    # ipakita lang ang gagawin, walang babaguhin
sshonly-update --no-rebuild # huwag i-rebuild ang gomux / ws proxy
```

**Unang beses lang** (kung wala pa ang `sshonly-update` sa VPS mo; ang bagong install ay mayroon na nito). Patakbuhin bilang root:
```
curl -fsSL https://raw.githubusercontent.com/noelrubio143/sshonly/main/update.sh -o /usr/local/bin/sshonly-update && sed -i 's/\r$//' /usr/local/bin/sshonly-update && chmod +x /usr/local/bin/sshonly-update && sshonly-update && applock on
```

#[App lock - isang key kada account / reseller]
```
applock on             # i-on ang lock (gagawa ng key na "default")
applock add juan       # bagong key para kay juan
applock del juan       # burahin ang key (hindi na gagana ang config na gumagamit nito)
applock rekey juan     # palitan ang key ni juan kapag na-leak
applock list           # lahat ng key
applock log            # sino ang gumamit ng key (account at IP)
applock off            # i-off ang lock at burahin ang lahat ng key
```
Ilagay sa payload ng naka-lock na config ang `X-Pass: <key>[crlf]`. Gamitin ang port 443 (TLS) para hindi makita ang key sa network. Ang add / del / rekey ay umiiral sa loob ng ~2 segundo, walang restart. Ang DNS tunnels (slipstream, vaydns, soar) ay lulusot sa lock kapag papunta sa SSH.

