# devtcl::env - .env parser and loader. Values are data: nothing is evaluated
# and no variable or command substitution takes place.

package require Tcl 8.6-
package require devtcl::result

namespace eval ::devtcl::env {
    namespace export parse parse_file load get
    namespace ensemble create
}

# parse text
#   Parse .env text into a dictionary. Supports comments, blank lines, an
#   "export " prefix, 'literal' values and "double quoted" values with the
#   escapes \n \r \t \" \\ and \$. In unquoted values, " #" starts a comment.
#   Errors have the errorcode {DEVTCL ENV PARSE line}.
proc ::devtcl::env::parse {text} {
    set result {}
    set number 0
    foreach line [split [string map {\r\n \n} $text] \n] {
        incr number
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} {
            continue
        }
        if {![regexp {^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$} \
                $line -> key raw]} {
            Fail $number "expected KEY=value"
        }
        dict set result $key [ParseValue $raw $number]
    }
    return $result
}

# parse_file path
#   Read and parse a .env file without touching the process environment.
proc ::devtcl::env::parse_file {path} {
    return [parse [::devtcl::result::read_file $path]]
}

# load ?path? ?-override boolean?
#   Parse a .env file (default ".env") and copy it to ::env. Variables that
#   already exist win unless -override is true. Returns the parsed dictionary.
proc ::devtcl::env::load {{path .env} args} {
    set override 0
    foreach {option value} $args {
        if {$option ne "-override" || ![string is boolean -strict $value]} {
            return -code error "usage: load ?path? ?-override boolean?"
        }
        set override $value
    }
    set values [parse_file $path]
    dict for {key value} $values {
        if {$override || ![info exists ::env($key)]} {
            set ::env($key) $value
        }
    }
    return $values
}

# get key ?default?
#   Return an environment variable, or default when it is unset. Without a
#   default, an unset variable is an error.
proc ::devtcl::env::get {key args} {
    if {[llength $args] > 1} {
        return -code error "usage: get key ?default?"
    }
    if {[info exists ::env($key)]} {
        return $::env($key)
    }
    if {[llength $args] == 1} {
        return [lindex $args 0]
    }
    return -code error -errorcode [list DEVTCL ENV MISSING $key] \
        "environment variable \"$key\" is not set"
}

# Turn the text after "=" into a value.
proc ::devtcl::env::ParseValue {raw number} {
    switch -- [string index $raw 0] {
        "#" {
            return ""
        }
        "'" {
            if {![regexp {^'([^']*)'\s*(?:#.*)?$} $raw -> value]} {
                Fail $number "unterminated or malformed single-quoted value"
            }
            return $value
        }
        "\"" {
            if {![regexp {^"((?:[^"\\]|\\.)*)"\s*(?:#.*)?$} $raw -> value]} {
                Fail $number "unterminated or malformed double-quoted value"
            }
            return [string map \
                {\\\\ \\ \\n \n \\r \r \\t \t \\\" \" \\$ $} $value]
        }
    }
    regsub {\s+#.*$} $raw "" raw
    return [string trimright $raw]
}

proc ::devtcl::env::Fail {number message} {
    return -level 2 -code error -errorcode [list DEVTCL ENV PARSE $number] \
        "invalid .env at line $number: $message"
}

package provide devtcl::env 0.1.0
