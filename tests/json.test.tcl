package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::json

proc json_error {text} {
    catch {::devtcl::json::decode $text} message options
    return [list [lindex [dict get $options -errorcode] end] $message]
}

test json-1.1 {nested document} -body {
    ::devtcl::json::decode \
        { {"a": [1, {"b": [[], {}]}], "c": {"d": null}, "e": true} }
} -result {a {1 {b {{} {}}}} c {d null} e true}

test json-1.2 {scalars} -body {
    lmap text {-0 1.5e+3 {""} {"x"} false} {
        ::devtcl::json::decode $text
    }
} -result {-0 1.5e+3 {} x false}

test json-1.3 {string escapes} -body {
    ::devtcl::json::decode {"\"\\\/\b\f\n\r\t\u00e9"}
} -result "\"\\/\b\f\n\r\t\u00e9"

test json-1.4 {surrogate pair becomes one character} -body {
    binary encode hex [encoding convertto utf-8 \
        [::devtcl::json::decode {"\ud83d\ude00"}]]
} -result f09f9880

test json-1.5 {null replacement, last duplicate key wins} -body {
    ::devtcl::json::decode -null NIL {{"a": 1, "a": [null, "null"]}}
} -result {a {NIL null}}

test json-1.6 {typed output keeps types} -body {
    ::devtcl::json::decode -typed {{"a": ["1", 1, null, true]}}
} -result {object {a {array {{string 1} {number 1} {null null} {boolean true}}}}}

foreach {id text position expected} {
    1  {}            0 {expected a value, got end of input}
    2  {[1,]}        3 {expected a value, got "]"}
    3  {[1 2]}       3 {expected "," or "]", got "2"}
    4  {{"a" 1}}     5 {expected ":" after the key, got "1"}
    5  {{a: 1}}      1 {expected a string key, got "a"}
    6  {{"a":1,}}    7 "expected a string key, got \"\}\""
    7  {01}          1 {unexpected "1" after the value}
    8  {"abc}        0 {unterminated string}
    9  {"\x"}        1 {invalid escape sequence}
    10 {"\u12g4"}    1 {invalid \u escape: expected 4 hex digits}
    11 {"\ud83d"}    1 {unpaired surrogate in \u escape}
    12 {[1}          2 {expected "," or "]", got end of input}
    13 {nul}         0 {expected a value, got "n"}
    14 {1 x}         2 {unexpected "x" after the value}
} {
    test json-2.$id "malformed: $text" -body {
        json_error $text
    } -result [list $position "invalid JSON at position $position (line 1,\
        column [expr {$position + 1}]): $expected"]
}

test json-2.20 {error on a later line} -body {
    json_error "{\n  \"a\": ?\n}"
} -result [list 9 {invalid JSON at position 9 (line 2, column 8):\
    expected a value, got "?"}]

test json-2.21 {raw control character} -body {
    lindex [json_error "\"a\nb\""] 0
} -result 2

test json-2.22 {nesting limit gives a clean error} -body {
    set ok [::devtcl::json::decode \
        [string repeat \[ 200][string repeat \] 200]]
    string match "*nesting is deeper than 200 levels" \
        [lindex [json_error [string repeat \[ 5000]] 1]
} -result 1

test json-3.1 {automatic scalars} -body {
    lmap value {1 -2.5 007 0x10 true null hi {}} {
        ::devtcl::json::encode $value
    }
} -result {1 -2.5 {"007"} {"0x10"} true null {"hi"} {""}}

test json-3.2 {string escapes} -body {
    ::devtcl::json::encode "a\"\\\n\t\x01\u00e9" string
} -result "\"a\\\"\\\\\\n\\t\\u0001\u00e9\""

test json-3.3 {schema} -body {
    ::devtcl::json::encode {name {Ann Lee} zip 0123 tags {a b} ok yes none x} {
        object {name string zip string tags {array string} ok boolean none null}
    }
} -result {{"name":"Ann Lee","zip":"0123","tags":["a","b"],"ok":true,"none":null}}

test json-3.4 {wildcard, nested and empty containers} -body {
    list [::devtcl::json::encode {a 1 b 2} {object {a number * string}}] \
        [::devtcl::json::encode {{x 1} {}} {array {object {}}}] \
        [::devtcl::json::encode {} array] [::devtcl::json::encode {} object]
} -result {{{"a":1,"b":"2"}} {[{"x":1},{}]} {[]} {{}}}

foreach {id value schema} {
    1 abc number   2 maybe boolean   3 "a \{" array   4 {a b c} object   5 x nope
} {
    test json-3.1$id "bad value for $schema" -body {
        catch {::devtcl::json::encode $value $schema} message options
        dict get $options -errorcode
    } -result {DEVTCL JSON ENCODE}
}

test json-4.1 {typed round trip is lossless} -body {
    set text {{"a":["1",1,null,"null",true,[],{}],"b":{"c":"x y"}}}
    string equal $text [::devtcl::json::encode_typed \
        [::devtcl::json::decode -typed $text]]
} -result 1

cleanupTests
