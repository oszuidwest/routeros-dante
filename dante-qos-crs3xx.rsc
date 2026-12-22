# dante-qos-crs3xx.rsc
# ALLEEN voor MikroTiks met een Marvell Prestera-switchchip (zoals de CRS3xx-serie),
# Voor RouterOS 7.x Stable met automap=yes. Beoordeeld voor 7.25.3.
# Gebaseerd op het Dante-voorbeeld in de MikroTik-documentatie (Quality of Service).

# Dante: DSCP 56 = tijdkritische PTP, DSCP 46 = audio en overige PTP
/interface/ethernet/switch/qos/profile
add name=dante-ptp dscp=56 pcp=7 traffic-class=7
add name=dante-audio dscp=46 pcp=5 traffic-class=5

# PTP eerst, dan audio, dan de rest
/interface/ethernet/switch/qos/tx-manager/queue
set [find where traffic-class=7] schedule=strict-priority
set [find where traffic-class=5] schedule=strict-priority

# Vertrouw de DSCP-waarden die de Dante-apparaten meesturen
/interface/ethernet/switch/qos/port
set [find] trust-l3=keep

/interface/ethernet/switch
set [find] qos-hw-offloading=yes
