#!/usr/bin/env tclsh
# A small CLI app that combines cli, env and log.
#
#   tclsh examples/server.tcl --help
#   tclsh examples/server.tcl start --port 9000 -v

set here [file dirname [file normalize [info script]]]
lappend auto_path [file join $here .. lib]
package require devtcl

# The command line wins over the environment, which wins over sample.env.
::devtcl::env::load [file join $here sample.env]

set spec [dict create \
    name server.tcl \
    description "Pretend to run a server." \
    options {{name verbose short v help "Show debug output"}} \
    commands [dict create start [dict create \
        description "Start the server" \
        options [list [dict create name port short p type value \
            default [::devtcl::env::get APP_PORT 8080] help "Port"]]]]]

try {
    set parsed [::devtcl::cli::parse $spec $argv]
} trap {DEVTCL CLI USAGE} message {
    puts stderr "error: $message"
    exit 2
}
set command [dict get $parsed command]
if {[dict get $parsed help] || $command eq ""} {
    puts [::devtcl::cli::help $spec $command]
    exit 0
}

if {[dict get $parsed options verbose]} {
    ::devtcl::log::configure -level DEBUG
}
::devtcl::log::debug "options parsed" count [dict size [dict get $parsed options]]
::devtcl::log::info "server started" \
    name [::devtcl::env::get APP_NAME] port [dict get $parsed options port]
