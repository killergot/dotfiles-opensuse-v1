function copylast --description 'Copy the last kitty shell command output'
    if not tty -s
        printf '%s\n' 'copylast works only from an interactive terminal.' >&2
        return 1
    end

    if not set -q KITTY_WINDOW_ID
        printf '%s\n' 'copylast works only inside kitty.' >&2
        return 1
    end

    if kitten @ launch --self --type=clipboard --stdin-source=@last_cmd_output --no-response >/dev/null 2>/dev/null
        return 0
    end

    printf '%s\n' 'copylast needs kitty remote control enabled.' >&2
    printf '%s\n' 'Use Ctrl+Alt+Y, or add `allow_remote_control yes` to kitty.conf.' >&2
    return 1
end
