# devtcl::log - leveled, structured logging.
#
# This namespace defines "info" and "error", so the built-in commands are
# always written as ::info and ::error here.

package require Tcl 8.6-

namespace eval ::devtcl::log {
    namespace export configure debug info warn error format_line
    namespace ensemble create
    variable levels {DEBUG 10 INFO 20 WARN 30 ERROR 40}
    variable colors {DEBUG 36 INFO 32 WARN 33 ERROR 31}
    variable config {-level INFO -channel stderr -color auto}
}

# configure ?-level name? ?-channel chan? ?-color auto|always|never?
#   Change logger settings and return all of them. "auto" colors terminals
#   only and honors NO_COLOR; "always" and "never" are explicit overrides.
proc ::devtcl::log::configure {args} {
    variable config
    variable levels
    if {[llength $args] % 2} {
        return -code error "missing value for \"[lindex $args end]\""
    }
    set updated $config
    foreach {option value} $args {
        switch -- $option {
            -level {
                set value [string toupper $value]
                if {![dict exists $levels $value]} {
                    return -code error "unknown log level \"$value\":\
                        must be DEBUG, INFO, WARN or ERROR"
                }
            }
            -color {
                if {$value ni {auto always never}} {
                    return -code error "bad -color \"$value\":\
                        must be auto, always or never"
                }
            }
            -channel {}
            default {
                return -code error "unknown option \"$option\":\
                    must be -level, -channel or -color"
            }
        }
        dict set updated $option $value
    }
    set config $updated
    return $config
}

# debug message ?key value ...?
#   Log at DEBUG level with optional structured fields.
proc ::devtcl::log::debug {message args} {
    Write DEBUG $message $args
}

# info message ?key value ...?
#   Log at INFO level with optional structured fields.
proc ::devtcl::log::info {message args} {
    Write INFO $message $args
}

# warn message ?key value ...?
#   Log at WARN level with optional structured fields.
proc ::devtcl::log::warn {message args} {
    Write WARN $message $args
}

# error message ?key value ...?
#   Log at ERROR level with optional structured fields. Does not throw.
proc ::devtcl::log::error {message args} {
    Write ERROR $message $args
}

# format_line level message fields ?seconds? ?color?
#   Build one log line. Control characters are escaped, so that logged data
#   cannot forge extra lines or send terminal escape sequences.
proc ::devtcl::log::format_line {level message fields {seconds ""} {color 0}} {
    variable colors
    if {[llength $fields] % 2} {
        return -code error "log fields must be key value pairs"
    }
    if {$seconds eq ""} {
        set seconds [clock seconds]
    }
    set label [format %-5s $level]
    if {$color} {
        set label "\033\[[dict get $colors $level]m$label\033\[0m"
    }
    set time [clock format $seconds -gmt 1 -format %Y-%m-%dT%H:%M:%SZ]
    set line "$time $label [Escape $message]"
    foreach {key value} $fields {
        append line " [Escape $key]=[Quote $value]"
    }
    return $line
}

proc ::devtcl::log::Write {level message fields} {
    variable config
    variable levels
    if {[dict get $levels $level]
            < [dict get $levels [dict get $config -level]]} {
        return
    }
    set chan [dict get $config -channel]
    puts $chan [format_line $level $message $fields "" [UseColor $chan]]
    flush $chan
}

proc ::devtcl::log::Escape {text} {
    set text [string map {\n \\n \r \\r \t \\t \033 \\e} $text]
    return [regsub -all {[\x00-\x1f\x7f]} $text ?]
}

proc ::devtcl::log::Quote {value} {
    if {$value ne "" && ![regexp {[\s"=\\[:cntrl:]]} $value]} {
        return $value
    }
    return "\"[Escape [string map {\\ \\\\ \" \\\"} $value]]\""
}

proc ::devtcl::log::UseColor {chan} {
    variable config
    switch -- [dict get $config -color] {
        always { return 1 }
        never { return 0 }
    }
    if {[::info exists ::env(NO_COLOR)] && $::env(NO_COLOR) ne ""} {
        return 0
    }
    # Tcl has no isatty. Terminal channels have extra options: -mode on Unix,
    # and -winsize or -inputmode on Tcl 9. Consoles in Tcl 8.6 on Windows
    # have none, so they count as plain output.
    set options [fconfigure $chan]
    foreach option {-mode -winsize -inputmode} {
        if {[dict exists $options $option]} {
            return 1
        }
    }
    return 0
}

package provide devtcl::log 0.1.0
