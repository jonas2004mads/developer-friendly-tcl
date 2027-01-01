# devtcl::json - JSON encoder and decoder.
#
# Tcl values carry no type, so "a b" may be a string, a list or a dictionary.
# There are two ways to stay precise:
#   * give "encode" a schema that describes the value
#   * use "decode -typed" and "encode_typed", which keep {type value} pairs
#     and round-trip any document without loss

package require Tcl 8.6-

namespace eval ::devtcl::json {
    namespace export decode encode encode_typed
    namespace ensemble create
    variable max_depth 200
    variable number_re {-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?}
    variable escapes [dict create \" \" \\ \\ / / b \b f \f n \n r \r t \t]
    variable encode_map {}
    for {set i 0} {$i < 32} {incr i} {
        lappend encode_map [format %c $i] [format {\u%04x} $i]
    }
    unset i
    set encode_map [concat \
        [list \" \\\" \\ \\\\ \n \\n \r \\r \t \\t \b \\b \f \\f] $encode_map]
}

# decode ?-typed? ?-null value? text
#   Parse JSON text. Objects become dictionaries, arrays become lists,
#   booleans become true/false and null becomes "null" or the -null value.
#   When a key is repeated, the last one wins.
#   With -typed, every value is a {type value} pair, where type is object,
#   array, string, number, boolean or null.
#   Errors name the position (from 0), line and column, and have the
#   errorcode {DEVTCL JSON PARSE position}.
proc ::devtcl::json::decode {args} {
    set typed 0
    set null null
    set usage "usage: decode ?-typed? ?-null value? text"
    if {[llength $args] == 0} {
        return -code error $usage
    }
    set text [lindex $args end]
    set options [lrange $args 0 end-1]
    while {[llength $options]} {
        set options [lassign $options option]
        if {$option eq "-typed"} {
            set typed 1
        } elseif {$option eq "-null" && [llength $options]} {
            set options [lassign $options null]
        } else {
            return -code error $usage
        }
    }
    set pos 0
    set value [ParseValue $text pos 0]
    SkipSpace $text pos
    if {$pos < [string length $text]} {
        Fail $text $pos "unexpected [Describe $text $pos] after the value"
    }
    if {$typed} {
        return $value
    }
    return [Untag $value $null]
}

# encode value ?schema?
#   Encode a Tcl value as compact JSON. schema is one of:
#     auto              (default) a scalar: JSON numbers, true, false and null
#                       stay bare, anything else becomes a string
#     string | number | boolean | null
#     {array schema}    a list whose elements all use schema
#     {object {key schema ...}}
#                       a dictionary; the key * covers keys not listed, which
#                       otherwise use auto
#   Errors have the errorcode {DEVTCL JSON ENCODE}.
proc ::devtcl::json::encode {value {schema auto}} {
    variable number_re
    lassign $schema type detail
    switch -- $type {
        auto {
            if {$value in {true false null} || [regexp "^$number_re\$" $value]} {
                return $value
            }
            return [EncodeString $value]
        }
        string {
            return [EncodeString $value]
        }
        number {
            if {![regexp "^$number_re\$" $value]} {
                EncodeFail "\"$value\" is not a JSON number"
            }
            return $value
        }
        boolean {
            if {![string is boolean -strict $value]} {
                EncodeFail "\"$value\" is not a boolean"
            }
            return [expr {$value ? "true" : "false"}]
        }
        null {
            return null
        }
        array {
            if {![string is list $value]} {
                EncodeFail "value for an array is not a list"
            }
            if {$detail eq ""} {
                set detail auto
            }
            set items {}
            foreach item $value {
                lappend items [encode $item $detail]
            }
            return "\[[join $items ,]\]"
        }
        object {
            if {[catch {dict size $value}]} {
                EncodeFail "value for an object is not a dictionary"
            }
            set members {}
            dict for {key item} $value {
                set sub auto
                foreach candidate [list $key *] {
                    if {[dict exists $detail $candidate]} {
                        set sub [dict get $detail $candidate]
                        break
                    }
                }
                lappend members "[EncodeString $key]:[encode $item $sub]"
            }
            return "{[join $members ,]}"
        }
    }
    EncodeFail "unknown schema type \"$type\""
}

# encode_typed value
#   Encode a {type value} pair, as returned by "decode -typed".
proc ::devtcl::json::encode_typed {value} {
    lassign $value type content
    switch -- $type {
        array {
            set items {}
            foreach item $content {
                lappend items [encode_typed $item]
            }
            return "\[[join $items ,]\]"
        }
        object {
            set members {}
            dict for {key item} $content {
                lappend members "[EncodeString $key]:[encode_typed $item]"
            }
            return "{[join $members ,]}"
        }
        string - number - boolean - null {
            return [encode $content $type]
        }
    }
    EncodeFail "unknown type \"$type\""
}

proc ::devtcl::json::EncodeString {value} {
    variable encode_map
    return "\"[string map $encode_map $value]\""
}

proc ::devtcl::json::EncodeFail {message} {
    return -level 2 -code error -errorcode {DEVTCL JSON ENCODE} \
        "cannot encode JSON: $message"
}

# Convert a typed value to plain Tcl data.
proc ::devtcl::json::Untag {value null} {
    lassign $value type content
    switch -- $type {
        object {
            set result {}
            dict for {key item} $content {
                dict set result $key [Untag $item $null]
            }
            return $result
        }
        array {
            set result {}
            foreach item $content {
                lappend result [Untag $item $null]
            }
            return $result
        }
        null {
            return $null
        }
    }
    return $content
}

# Parse the value at pos and move pos past it. Returns a typed value.
proc ::devtcl::json::ParseValue {text posVar depth} {
    upvar 1 $posVar pos
    variable max_depth
    variable number_re
    SkipSpace $text pos
    if {$depth > $max_depth} {
        Fail $text $pos "nesting is deeper than $max_depth levels"
    }
    set char [string index $text $pos]
    switch -- $char {
        "\{" { return [list object [ParseObject $text pos $depth]] }
        "\[" { return [list array [ParseArray $text pos $depth]] }
        "\"" { return [list string [ParseString $text pos]] }
    }
    if {[regexp -start $pos -- "\\A$number_re" $text number]} {
        incr pos [string length $number]
        return [list number $number]
    }
    if {[regexp -start $pos {\A(?:true|false|null)} $text word]} {
        incr pos [string length $word]
        return [list [expr {$word eq "null" ? "null" : "boolean"}] $word]
    }
    Fail $text $pos "expected a value, got [Describe $text $pos]"
}

proc ::devtcl::json::ParseObject {text posVar depth} {
    upvar 1 $posVar pos
    incr pos
    set result {}
    SkipSpace $text pos
    if {[string index $text $pos] eq "\}"} {
        incr pos
        return $result
    }
    while 1 {
        SkipSpace $text pos
        if {[string index $text $pos] ne "\""} {
            Fail $text $pos \
                "expected a string key, got [Describe $text $pos]"
        }
        set key [ParseString $text pos]
        SkipSpace $text pos
        if {[string index $text $pos] ne ":"} {
            Fail $text $pos \
                "expected \":\" after the key, got [Describe $text $pos]"
        }
        incr pos
        dict set result $key [ParseValue $text pos [expr {$depth + 1}]]
        if {[EndOfItem $text pos "\}"]} {
            return $result
        }
    }
}

proc ::devtcl::json::ParseArray {text posVar depth} {
    upvar 1 $posVar pos
    incr pos
    set result {}
    SkipSpace $text pos
    if {[string index $text $pos] eq "\]"} {
        incr pos
        return $result
    }
    while 1 {
        lappend result [ParseValue $text pos [expr {$depth + 1}]]
        if {[EndOfItem $text pos "\]"]} {
            return $result
        }
    }
}

# Consume "," (returns 0) or the closing character (returns 1).
proc ::devtcl::json::EndOfItem {text posVar close} {
    upvar 1 $posVar pos
    SkipSpace $text pos
    set char [string index $text $pos]
    if {$char ni [list , $close]} {
        Fail $text $pos \
            "expected \",\" or \"$close\", got [Describe $text $pos]"
    }
    incr pos
    return [expr {$char eq $close}]
}

proc ::devtcl::json::ParseString {text posVar} {
    upvar 1 $posVar pos
    variable escapes
    set start $pos
    incr pos
    set result ""
    while 1 {
        if {[regexp -start $pos {\A[^"\\\x00-\x1f]+} $text chunk]} {
            append result $chunk
            incr pos [string length $chunk]
        }
        set char [string index $text $pos]
        if {$char eq ""} {
            Fail $text $start "unterminated string"
        }
        if {$char eq "\""} {
            incr pos
            return $result
        }
        if {$char ne "\\"} {
            Fail $text $pos "unescaped control character in string"
        }
        set escape [string index $text $pos+1]
        if {[dict exists $escapes $escape]} {
            append result [dict get $escapes $escape]
            incr pos 2
        } elseif {$escape eq "u"} {
            append result [ParseUnicode $text pos]
        } else {
            Fail $text $pos "invalid escape sequence"
        }
    }
}

# Parse \uXXXX, or a surrogate pair of two such escapes.
proc ::devtcl::json::ParseUnicode {text posVar} {
    upvar 1 $posVar pos
    if {![regexp -start $pos {\A\\u([0-9a-fA-F]{4})} $text -> hex]} {
        Fail $text $pos "invalid \\u escape: expected 4 hex digits"
    }
    scan $hex %x code
    if {$code < 0xD800 || $code > 0xDFFF} {
        incr pos 6
        return [format %c $code]
    }
    if {$code > 0xDBFF || ![regexp -start $pos \
            {\A\\u[0-9a-fA-F]{4}\\u([dD][c-fC-F][0-9a-fA-F]{2})} \
            $text -> hex]} {
        Fail $text $pos "unpaired surrogate in \\u escape"
    }
    scan $hex %x low
    incr pos 12
    if {[package vsatisfies [package provide Tcl] 9-]} {
        return [format %c \
            [expr {0x10000 + (($code - 0xD800) << 10) + ($low - 0xDC00)}]]
    }
    # Tcl 8.6 stores characters outside the BMP as surrogate pairs.
    return [format %c%c $code $low]
}

proc ::devtcl::json::SkipSpace {text posVar} {
    upvar 1 $posVar pos
    if {[regexp -start $pos {\A[ \t\r\n]+} $text space]} {
        incr pos [string length $space]
    }
}

proc ::devtcl::json::Describe {text pos} {
    set char [string index $text $pos]
    if {$char eq ""} {
        return "end of input"
    }
    return "\"$char\""
}

proc ::devtcl::json::Fail {text pos message} {
    set before [split [string range $text 0 $pos-1] \n]
    set line [llength $before]
    if {$pos == 0} {
        set line 1
    }
    set column [expr {[string length [lindex $before end]] + 1}]
    return -level 2 -code error -errorcode [list DEVTCL JSON PARSE $pos] \
        "invalid JSON at position $pos (line $line, column $column): $message"
}

package provide devtcl::json 0.1.0
