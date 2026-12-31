# Shared Swift source inventory, sourced from the project root by bash.
desk_sources=()
desk_library=()
while IFS= read -r source; do
    desk_sources+=("$source")
    if [[ "${source##*/}" != Entry.swift ]]; then desk_library+=("$source"); fi
done < <(find Sources/Desk -type f -name '*.swift' | LC_ALL=C sort)
[[ ${#desk_sources[@]} -eq $((${#desk_library[@]} + 1)) ]] || { echo "Expected one Orbit entry point" >&2; exit 1; }
