#!/bin/bash
# Does one free, self-signed certificate give every build the same identity?
# Uses a throwaway key that never leaves this Mac. Changes nothing in Orbit.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
work="$(mktemp -d)"; cd "$work"
ssl=/usr/bin/openssl; $ssl version
chain="$HOME/Library/Keychains/identity.keychain-db"
security create-keychain -p identity "$chain"; security unlock-keychain -p identity "$chain"; security set-keychain-settings "$chain"
security list-keychains -d user -s "$chain"; security default-keychain -d user -s "$chain"
cat > req.cnf <<'C'
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=Orbit identity test
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
C
for kind in ec rsa; do
    if [[ $kind == ec ]]; then $ssl ecparam -name prime256v1 -genkey -noout -out $kind.key; else $ssl genrsa -out $kind.key 2048 2>/dev/null; fi
    $ssl req -x509 -new -key $kind.key -days 9000 -sha256 -config req.cnf -out $kind.crt
    $ssl pkcs12 -export -inkey $kind.key -in $kind.crt -name "orbit-$kind" -passout pass:x -out $kind.p12
    security import $kind.p12 -k "$chain" -P x -T /usr/bin/codesign > /dev/null
    security set-key-partition-list -S apple-tool:,apple: -s -k identity "$chain" > /dev/null 2>&1
    hash="$($ssl x509 -in $kind.crt -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')"
    echo "== $kind $hash"; security find-identity -p codesigning "$chain" | grep "$hash"
    cat > main.swift <<'S'
import Foundation
import Security
let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "identity.test", kSecAttrAccount as String: "a"]
SecKeychainSetUserInteractionAllowed(false)
if CommandLine.arguments[1] == "put" { print(BUILD, "put", SecItemAdd(q.merging([kSecValueData as String: Data("x".utf8)]) { $1 } as CFDictionary, nil)) }
else { var v: CFTypeRef?; print(BUILD, "get", SecItemCopyMatching(q.merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &v)) }
S
    for b in 1 2; do
        mkdir -p $kind$b; sed "s/BUILD/$b/" main.swift > $kind$b/main.swift; xcrun swiftc -swift-version 5 -suppress-warnings $kind$b/main.swift -o $kind$b/app
        codesign --force --sign "$hash" --timestamp=none --identifier local.kiyi.desktop $kind$b/app; echo "sign $b: $?"
        codesign --verify --strict --verbose=2 $kind$b/app; echo "verify $b without trust: $?"
        codesign -d -r- $kind$b/app 2>&1 | grep designated
    done
    security delete-generic-password -s identity.test "$chain" > /dev/null 2>&1
    perl -e 'alarm 8; exec @ARGV' ./${kind}1/app put; perl -e 'alarm 8; exec @ARGV' ./${kind}1/app get; perl -e 'alarm 8; exec @ARGV' ./${kind}2/app get
done
pgrep -x SecurityAgent && echo 'a window was opened'; exit 0
