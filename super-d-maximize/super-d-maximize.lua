-- >>> super-d-maximize >>>
-- SUPER + D: maximize toggle (as upstream), but also tell the lone-SUPER "search on release" shortcut another key was
-- pressed, so letting go of SUPER does not open the search/overview.
-- Two separate binds on purpose: a single Lua function that dispatches the global shortcut AND toggles maximize also ran
-- on key release, so one tap maximized and immediately restored.
hl.unbind("SUPER + D")
hl.bind("SUPER + D", hl.dsp.global("quickshell:searchToggleReleaseInterrupt"))
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }), { description = "Window: Maximize" })
-- <<< super-d-maximize <<<
