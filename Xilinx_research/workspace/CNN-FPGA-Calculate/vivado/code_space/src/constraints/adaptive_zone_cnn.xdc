# ============================================================
# Adaptive Zone CNN IP Clock Constraint
#
# Target clock:
#   100 MHz
#   Period = 10 ns
# ============================================================

create_clock \
    -name aclk \
    -period 20.000 \
    -waveform {0.000 10.000} \
    [get_ports aclk]