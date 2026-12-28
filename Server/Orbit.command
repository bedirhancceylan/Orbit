#!/bin/bash -p
# Finder launcher for a private Orbit server. No arguments or third-party setup.
set +x
set -euo pipefail
umask 077

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

[[ $# -eq 0 ]] || fail 'Bu menü komut satırı parametresi almaz.'
[[ -n ${HOME:-} && $HOME = /* && $HOME != / && -d $HOME ]] || fail 'Geçerli bir Mac kullanıcı klasörü bulunamadı.'
server_dir="$(cd -P -- "$(/usr/bin/dirname "$0")" && pwd -P)"
for filename in main.mjs service.mjs storage.mjs invite.mjs; do
    [[ -f "$server_dir/$filename" ]] || fail 'Orbit.command dosyasını Server klasöründe sakla.'
done
storage="$HOME/Library/Application Support/OrbitServer"
database="$storage/server.sqlite"
node_path=""
find_node() {
    local candidate version
    for candidate in /opt/homebrew/bin/node /usr/local/bin/node /usr/bin/node "$(command -v node || true)"; do
        [[ "$candidate" = /* && -f "$candidate" && -x "$candidate" ]] || continue
        version="$(/usr/bin/env -i PATH=/usr/bin:/bin "$candidate" --version 2>/dev/null)" || continue
        if [[ "$version" =~ ^v([0-9]+)\. ]] && (( BASH_REMATCH[1] >= 24 )); then
            node_path="$candidate"
            return
        fi
    done
    fail 'Node.js 24 veya daha yeni bir sürüm bulunamadı. Sunucuyu Node’un kurulu olduğu bir Mac’te aç. Hiçbir paket yüklenmedi.'
}

printf '\n  Orbit  ·  Özel sunucu\n\n'
printf '  1   Sunucuyu başlat\n  2   Hesap daveti oluştur\n  3   Parola sıfırlama kodu oluştur\n  0   Çık\n\n'
printf 'Seçimin  '
IFS= read -r choice || exit 0
case "$choice" in
    0|'') exit 0 ;;
    1|2|3) ;;
    *) fail 'Lütfen 1, 2, 3 veya 0 gir.' ;;
esac

find_node
[[ ! -L "$storage" && ! -L "$database" ]] || fail 'Sunucu dizini ve veritabanı sembolik bağlantı olamaz.'
if [[ $choice == 1 ]]; then
    if [[ ! -e "$storage" ]]; then
        /bin/mkdir -m 700 "$storage" || fail 'Özel sunucu klasörü oluşturulamadı.'
    fi
    [[ -d "$storage" && -O "$storage" ]] || fail 'Sunucu dizini bu kullanıcıya ait olmalı.'
    printf '\nBu pencereyi açık tut. Durdurmak için Control + C kullan.\n'
    printf 'Davet veya parola sıfırlama için Orbit.command dosyasını tekrar aç.\n'
    printf 'Arkadaşların için özel bir HTTPS bağlantısı gerekir. Belgede Docs/Accounts.md bölümüne bak.\n\n'
    exec /usr/bin/env -i PATH=/usr/bin:/bin ORBIT_DB="$database" ORBIT_PRIVATE=1 PORT=8075 "$node_path" "$server_dir/main.mjs"
fi

[[ -f "$database" && -O "$database" ]] || fail 'Önce Orbit.command içinde 1 ile sunucuyu başlat.'
if [[ $choice == 2 ]]; then
    purpose=signup
    printf '\nBu e-posta adresinin davet ettiğin kişiye ait olduğunu doğrula.\n'
else
    purpose=reset
    printf '\nDikkat! Bu kod hesaba yeni parola koymayı sağlar.\n'
    printf 'Hesap sahibinin kimliğini doğruladıysan EVET yaz  '
    IFS= read -r confirmed || exit 0
    [[ "$confirmed" == EVET ]] || exit 0
fi
printf 'E-posta adresi (yazdıkların görünmez)  '
IFS= read -r -s address || exit 0
printf '\nE-posta adresini tekrar gir  '
IFS= read -r -s repeated || exit 0
printf '\n'
[[ -n "$address" && "$address" == "$repeated" ]] || fail 'İki adres farklı veya boş. Kod oluşturulmadı.'
printf '\nTek kullanımlık kodu özel olarak ilet. Terminal penceresini paylaşma.\n\n'
printf '%s\n' "$address" | /usr/bin/env -i PATH=/usr/bin:/bin ORBIT_DB="$database" "$node_path" "$server_dir/invite.mjs" "$purpose" --stdin
unset address repeated
printf '\nKodu aldıktan sonra bu pencereyi kapatmak için Return tuşuna bas. '
IFS= read -r _ || exit 0
