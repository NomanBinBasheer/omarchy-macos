#pragma once

#include <string_view>

// "Move window to workspace 4", or "silently to": which of the monitor's ten a key
// moves a window to, by the name Omarchy gives it. 0 for any other key.
constexpr int moveSlot(std::string_view name) {
    if (!name.starts_with("Move window "))
        return 0;
    name.remove_prefix(12);
    if (name.starts_with("silently "))
        name.remove_prefix(9);
    if (!name.starts_with("to workspace "))
        return 0;
    name.remove_prefix(13);
    if (name == "10")
        return 10;
    return name.size() == 1 && name[0] >= '1' && name[0] <= '9' ? name[0] - '0' : 0;
}
