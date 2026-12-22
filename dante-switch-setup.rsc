# dante-switch-setup.rsc (RouterOS v7)
# Minimal configuration for a dedicated Dante switch with no WAN or internet access.

# Wait for the interfaces to appear after the reset.
:delay 15s

# Enable IGMP snooping and run the local querier.
/interface bridge
add name=bridge-dante igmp-snooping=yes multicast-querier=yes

# Add all Ethernet and SFP+ interfaces to the bridge.
:foreach i in=[/interface ethernet find] do={
    :local ifName [/interface ethernet get $i name]
    /interface bridge port add bridge=bridge-dante interface=$ifName
}

# Assign the management address.
/ip address
add address=192.168.168.1/24 interface=bridge-dante

# Serve DHCP leases without a default gateway or DNS servers.
/ip pool
add name=pool-dante ranges=192.168.168.101-192.168.168.200
/ip dhcp-server
add address-pool=pool-dante interface=bridge-dante name=dhcp-dante disabled=no
/ip dhcp-server network
add address=192.168.168.0/24 dns-none=yes
