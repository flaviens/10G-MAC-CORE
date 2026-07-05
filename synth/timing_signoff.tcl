set pdk_base "/home/arjun/.ciel/ciel/sky130/versions/0fe599b2afb6708d281543108caf8310912f54af/sky130A/libs.ref/sky130_fd_sc_hd"
read_lef $pdk_base/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $pdk_base/lef/sky130_fd_sc_hd.lef
read_liberty $pdk_base/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
read_def mac_top_routed.def
read_sdc mac_top.sdc
echo " 1. SETUP TIMING CHECK (MAX DELAY)"
report_checks -path_delay max -format full_clock_expanded -endpoint_count 5
echo " 2. HOLD TIMING CHECK (MIN DELAY)"
report_checks -path_delay min -format full_clock_expanded -endpoint_count 5
echo " 3. OVERALL SLACK SUMMARY"
report_wns
report_tns
exit
