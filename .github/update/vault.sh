#!/bin/bash
# Two builds of the same app have different ad-hoc signatures. This checks with
# the real code of Orbit that the second build never opens a password window
# for an item of the first one, that it can still replace the item, and that an
# update can carry the session over without a file.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
cd "$(dirname "$0")/../.."
work="$(mktemp -d)"
chain="$HOME/Library/Keychains/vault.keychain-db"
security create-keychain -p vault "$chain"; security unlock-keychain -p vault "$chain"; security set-keychain-settings "$chain"
security list-keychains -d user -s "$chain"; security default-keychain -d user -s "$chain"
{ echo 'import Foundation'; echo 'import Security'; sed -n '/^enum OrbitSessionVault {/,/^}/p' Sources/Desk/Accounts/CommunityAPI.swift; } > "$work/vault.swift"
cat > "$work/main.swift" <<'S'
import Foundation
import Security
let origin = URL(string:"https://example.invalid")!
let stamp = VERSION
switch CommandLine.arguments[1] {
case "put": print(stamp, "put", OrbitSessionVault.put(CommandLine.arguments[2], for:origin))
case "remove": OrbitSessionVault.remove(origin); print(stamp, "removed")
case "probe":
    let q: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.kiyi.desktop.OrbitSession", kSecAttrAccount as String:"probe"]
    SecKeychainSetUserInteractionAllowed(false)
    if CommandLine.arguments[2] == "make" { print(stamp, "make", SecItemAdd(q.merging([kSecValueData as String:Data("p".utf8)]) { $1 } as CFDictionary, nil)); break }
    var item: CFTypeRef?
    print(stamp, "ref", SecItemCopyMatching(q.merging([kSecReturnRef as String:true]) { $1 } as CFDictionary, &item))
    print(stamp, "SecItemDelete", SecItemDelete(q as CFDictionary))
    if let item { print(stamp, "SecKeychainItemDelete", SecKeychainItemDelete(item as! SecKeychainItem)) }
    print(stamp, "add", SecItemAdd(q.merging([kSecValueData as String:Data("p".utf8)]) { $1 } as CFDictionary, nil))
case "offer":
    let offer = SessionRelay.Offer(Data(CommandLine.arguments[2].utf8), in:URL.temporaryDirectory)
    print(stamp, "offer", offer != nil); fflush(stdout); sleep(4)
    withExtendedLifetime(offer) {}
case "adopt":
    let session = SessionRelay.collect(from:URL.temporaryDirectory).flatMap { String(data:$0, encoding:.utf8) }
    print(stamp, "adopt", session.map { OrbitSessionVault.put($0, for:origin) } as Any)
default: print(stamp, "fetch", OrbitSessionVault.fetch(origin))
}
S
for v in 1 2; do
    sed "s/VERSION/$v/" "$work/main.swift" > "$work/$v.swift"; mkdir "$work/$v"; mv "$work/$v.swift" "$work/$v/main.swift"
    xcrun swiftc -swift-version 5 -suppress-warnings "$work/vault.swift" Sources/Engine/SessionRelay.swift "$work/$v/main.swift" -o "$work/app$v"
    codesign --force --sign - --identifier local.kiyi.desktop "$work/app$v"
done
check(){ local want="$1"; shift; local got; got="$(perl -e 'alarm 8; exec @ARGV' "$@")" || { echo "FAIL timed out: $*"; exit 1; }
    echo "$got"; [[ "$got" == "$want" ]] || { echo "FAIL expected $want"; exit 1; }; }
"$work/app1" probe make; perl -e 'alarm 8; exec @ARGV' "$work/app2" probe replace || echo "probe $?"
check '1 put true' "$work/app1" put first
check '1 fetch found("first")' "$work/app1" fetch
check '2 fetch locked' "$work/app2" fetch
check '2 put true' "$work/app2" put second
check '2 fetch found("second")' "$work/app2" fetch
check '1 fetch locked' "$work/app1" fetch
check '2 removed' "$work/app2" remove
check '1 fetch missing' "$work/app1" fetch
check '1 put true' "$work/app1" put third
"$work/app1" offer third & sleep 1
check '2 adopt Optional(true)' "$work/app2" adopt
check '2 fetch found("third")' "$work/app2" fetch
check '2 adopt nil' "$work/app2" adopt
wait
if pgrep -x SecurityAgent; then echo 'FAIL a system window was opened'; exit 1; fi
echo 'PASS a new build never asks for the Mac password'
