function copylast --description 'Copy the last kitty shell command output'
    if not tty -s
        printf '%s\n' 'copylast works only from an interactive terminal.' >&2
        return 1
    end

    if not set -q KITTY_WINDOW_ID
        printf '%s\n' 'copylast works only inside kitty.' >&2
        return 1
    end

    if kitten @ launch --self --source-window "id:$KITTY_WINDOW_ID" --type=clipboard --stdin-source=@last_cmd_output >/dev/null
        return 0
    end

    printf '%s\n' 'copylast: could not copy the last command output (see kitty error above).' >&2
    printf '%s\n' 'After enabling `allow_remote_control yes` in kitty.conf, restart kitty. Ctrl+Alt+Y also works.' >&2
    return 1
end
