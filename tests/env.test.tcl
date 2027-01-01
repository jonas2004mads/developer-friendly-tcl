package require tcltest 2.3
namespace import ::tcltest::*

set root [file dirname [file dirname [file normalize [info script]]]]
lappend auto_path [file join $root lib]
package require devtcl::env

proc env_error {text} {
    catch {::devtcl::env::parse $text} message options
    return [list [dict get $options -errorcode] $message]
}

test env-1.1 {comments, blanks, export and spacing} -body {
    ::devtcl::env::parse "# note\n\nA=1\nexport B = two words  \r\n  C=\n"
} -result {A 1 B {two words} C {}}

test env-1.2 {inline comments need leading space} -body {
    ::devtcl::env::parse "A=x#y # note\nB= # note\nC='q' # note"
} -result {A x#y B {} C q}

test env-1.3 {double quotes process escapes} -body {
    dict get [::devtcl::env::parse {A="a\n\"b\" \\n \$x # c"}] A
} -result "a\n\"b\" \\n \$x # c"

test env-1.4 {single quotes are literal} -body {
    dict get [::devtcl::env::parse {A='a\n "b"'}] A
} -result {a\n "b"}

test env-1.5 {values are never evaluated} -body {
    set ::hit 0
    set got [::devtcl::env::parse {A=[set ::hit 1] $root}]
    list $::hit [dict get $got A]
} -result {0 {[set ::hit 1] $root}}

test env-1.6 {value may contain equals signs; last key wins} -body {
    ::devtcl::env::parse "A=1\nA=b=c"
} -result {A b=c}

test env-2.1 {missing equals sign reports the line} -body {
    env_error "A=1\noops"
} -result {{DEVTCL ENV PARSE 2} {invalid .env at line 2: expected KEY=value}}

test env-2.2 {invalid key} -body {
    lindex [env_error "1A=x"] 0
} -result {DEVTCL ENV PARSE 1}

test env-2.3 {unterminated quotes and trailing garbage} -body {
    list [lindex [env_error {A="x}] 0] [lindex [env_error {A='x}] 0] \
        [lindex [env_error {A="x" y}] 0]
} -result {{DEVTCL ENV PARSE 1} {DEVTCL ENV PARSE 1} {DEVTCL ENV PARSE 1}}

test env-3.1 {load keeps existing variables unless overridden} -setup {
    set file [makeFile "DEVTCL_A=new\nDEVTCL_B=b" sample.env]
    set ::env(DEVTCL_A) old
} -body {
    ::devtcl::env::load $file
    set first $::env(DEVTCL_A)
    ::devtcl::env::load $file -override 1
    list $first $::env(DEVTCL_A) [::devtcl::env::get DEVTCL_B]
} -cleanup {
    unset -nocomplain ::env(DEVTCL_A) ::env(DEVTCL_B)
    removeFile sample.env
} -result {old new b}

test env-3.2 {get with default and missing} -body {
    list [::devtcl::env::get DEVTCL_NONE fallback] \
        [catch {::devtcl::env::get DEVTCL_NONE} message] $message
} -result {fallback 1 {environment variable "DEVTCL_NONE" is not set}}

test env-3.3 {missing file} -body {
    ::devtcl::env::load /no/such/file.env
} -returnCodes error -match glob -result {cannot read "/no/such/file.env": *}

cleanupTests
