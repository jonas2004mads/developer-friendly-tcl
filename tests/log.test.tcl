package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::log

# Run a script with the logger writing to a file; return what was logged.
proc capture {script args} {
    set path [makeFile "" log.txt]
    set chan [open $path w]
    set saved [::devtcl::log::configure]
    ::devtcl::log::configure -channel $chan {*}$args
    try {
        uplevel 1 $script
    } finally {
        ::devtcl::log::configure {*}$saved
        close $chan
    }
    set chan [open $path]
    set text [read $chan]
    close $chan
    removeFile log.txt
    return $text
}

test log-1.1 {line format with fields} -body {
    ::devtcl::log::format_line INFO started {port 80 path {a b} empty {}} 0
} -result {1970-01-01T00:00:00Z INFO  started port=80 path="a b" empty=""}

test log-1.2 {quoting} -body {
    ::devtcl::log::format_line WARN x [list k "a\"b\\c"] 0
} -result {1970-01-01T00:00:00Z WARN  x k="a\"b\\c"}

test log-1.3 {control characters cannot forge lines} -body {
    ::devtcl::log::format_line INFO "a\nb\033\x01" [list k "c\nd"] 0
} -result {1970-01-01T00:00:00Z INFO  a\nb\e? k="c\nd"}

test log-1.4 {odd fields are an error} -body {
    ::devtcl::log::format_line INFO x {a} 0
} -returnCodes error -result {log fields must be key value pairs}

test log-2.1 {level filtering} -body {
    set text [capture {
        ::devtcl::log::debug d
        ::devtcl::log::info i
        ::devtcl::log::warn w
        ::devtcl::log::error e
    } -level warn]
    regexp -all -inline {(?:DEBUG|INFO|WARN|ERROR) +\w} $text
} -result {{WARN  w} {ERROR e}}

test log-2.2 {auto color is off for files, always forces it} -body {
    set plain [capture {::devtcl::log::info x}]
    set color [capture {::devtcl::log::info x} -color always]
    list [string match "*\033*" $plain] [string match "*\033\\\[32mINFO*" $color]
} -result {0 1}

test log-2.3 {NO_COLOR wins over terminal detection} -setup {
    set had [info exists ::env(NO_COLOR)]
    if {$had} {set old $::env(NO_COLOR)}
    # Simulate a terminal channel.
    rename ::fconfigure ::real_fconfigure
    proc ::fconfigure {args} {return {-mode 9600,n,8,1}}
} -body {
    unset -nocomplain ::env(NO_COLOR)
    set without [::devtcl::log::UseColor stderr]
    set ::env(NO_COLOR) 1
    list $without [::devtcl::log::UseColor stderr]
} -cleanup {
    rename ::fconfigure {}
    rename ::real_fconfigure ::fconfigure
    unset -nocomplain ::env(NO_COLOR)
    if {$had} {set ::env(NO_COLOR) $old}
} -result {1 0}

test log-3.1 {bad configuration leaves settings alone} -body {
    set before [::devtcl::log::configure]
    set codes [list \
        [catch {::devtcl::log::configure -color never -level loud}] \
        [catch {::devtcl::log::configure -color pink}] \
        [catch {::devtcl::log::configure -nope 1}] \
        [catch {::devtcl::log::configure -level}]]
    list $codes [expr {$before eq [::devtcl::log::configure]}]
} -result {{1 1 1 1} 1}

cleanupTests
