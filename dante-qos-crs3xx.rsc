# dante-qos-crs3xx.rsc
# Requires a supported Marvell Prestera switch chip, such as the one in the CRS326.
# For RouterOS 7.x Stable with automap=yes. Reviewed for 7.25.3.
# Based on the Dante example in the MikroTik Quality of Service documentation.

# Dante hardware uses DSCP 56 for time-critical PTP events and 46 for audio and other PTP traffic.
/interface/ethernet/switch/qos/profile
add name=dante-ptp dscp=56 pcp=7 traffic-class=7
add name=dante-audio dscp=46 pcp=5 traffic-class=5

# Serve queue 7 first, then queue 5, then the remaining traffic.
/interface/ethernet/switch/qos/tx-manager/queue
set [find where traffic-class=7] schedule=strict-priority
set [find where traffic-class=5] schedule=strict-priority

# Trust and preserve the DSCP values set by the source devices.
/interface/ethernet/switch/qos/port
set [find] trust-l3=keep

/interface/ethernet/switch
set [find] qos-hw-offloading=yes
