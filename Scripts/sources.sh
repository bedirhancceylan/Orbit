# Shared Swift source inventory, sourced from the project root by bash.
desk_sources=()
desk_library=()
while IFS= read -r source; do
    desk_sources+=("$source")
    if [[ "${source##*/}" != Entry.swift ]]; then desk_library+=("$source"); fi
done < <(find Sources/Desk -type f -name '*.swift' | LC_ALL=C sort)
# The widgets of macOS are a program of their own. They share only what they draw.
widget_sources=(
    Sources/Desk/Desktop/OrbitFormat.swift Sources/Desk/UI/ColorValue.swift Sources/Desk/System/BatteryCharge.swift
    Sources/Desk/Ink/StudyTopicInk.swift Sources/Desk/Clocks/ClockSolarDisplay.swift
    Sources/Desk/Personal/River{Scene,Sky,Animals,Predators,Visit,Wildlife,Description,Shade,Tape,Layers}.swift
    Sources/Desk/UI/EndlessMotion.swift Sources/Desk/UI/Cadence.swift
    Sources/Desk/SystemWidgets/*.swift Sources/Widgets/*.swift
)
for source in "${widget_sources[@]}"; do [[ -f "$source" ]] || { echo "Missing $source" >&2; exit 1; }; done
[[ ${#desk_sources[@]} -eq $((${#desk_library[@]} + 1)) ]] || { echo "Expected one Orbit entry point" >&2; exit 1; }
