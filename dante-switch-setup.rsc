# dante-switch-setup.rsc (RouterOS v7)
# Kale Dante-switch: geen WAN, geen internet. Voor een apparaat zonder configuratie.

# Wacht tot de poorten er zijn na de reset
:delay 15s

# Bridge met IGMP snooping en querier
/interface bridge
add name=bridge-dante igmp-snooping=yes multicast-querier=yes

# Alle poorten in de bridge
:foreach i in=[/interface ethernet find] do={
    :local ifName [/interface ethernet get $i name]
    /interface bridge port add bridge=bridge-dante interface=$ifName
}

# Beheeradres
/ip address
add address=192.168.168.1/24 interface=bridge-dante

# DHCP zonder gateway en DNS
/ip pool
add name=pool-dante ranges=192.168.168.101-192.168.168.200
/ip dhcp-server
add address-pool=pool-dante interface=bridge-dante name=dhcp-dante disabled=no
/ip dhcp-server network
add address=192.168.168.0/24 dns-none=yes
