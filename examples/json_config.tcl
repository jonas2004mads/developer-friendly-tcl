#!/usr/bin/env tclsh
# Read, change and re-encode JSON, then show a parse error.

lappend auto_path \
    [file join [file dirname [file normalize [info script]]] .. lib]
package require devtcl

set config [::devtcl::json::decode \
    {{"name": "demo", "zip": "0123", "ports": [80, 443], "debug": false}}]
dict set config debug true
dict lappend config ports 8080

puts [::devtcl::json::encode $config {
    object {name string zip string ports {array number} debug boolean}
}]

if {[catch {::devtcl::json::decode {{"ports": [80, 443}}} message options]} {
    puts [::devtcl::result::format_error $message $options]
}
