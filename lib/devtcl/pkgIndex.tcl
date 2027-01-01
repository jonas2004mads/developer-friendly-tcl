# Package index for devtcl. Add the parent directory ("lib") to auto_path.
package ifneeded devtcl 0.1.0 [list source [file join $dir devtcl.tcl]]
foreach module {result env log cli json check} {
    package ifneeded devtcl::$module 0.1.0 \
        [list source [file join $dir $module.tcl]]
}
unset module
