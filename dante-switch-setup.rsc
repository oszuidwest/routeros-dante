# dante-switch-setup.rsc (RouterOS v7, reviewed for 7.25.3)
# Dedicated Dante switch. Port 1 (internet) is the uplink that gives the switch itself internet access.
# The clients on the Dante ports get no gateway and cannot reach the internet through the switch.

# Wait for the interfaces to appear after the reset.
:delay 15s

# Give every switch its own name.
/system identity
set name=zwfm-dante-01

# Name the ports after the numbers on the front panel: port 1 is the uplink, ports 2 to 24 are for Dante.
/interface ethernet
set [find default-name=ether1] name=internet
:for i from=2 to=24 do={
    :local n $i
    :if ($i < 10) do={ :set n ("0" . $i) }
    /interface ethernet set [find default-name=("ether" . $i)] name=("dante-" . $n)
}

# The SFP+ ports are not used.
/interface ethernet set [find default-name~"^sfp"] disabled=yes

# Enable IGMP snooping and run the local querier.
/interface bridge
add name=bridge-dante igmp-snooping=yes multicast-querier=yes

# Add the Dante ports to the bridge.
:foreach i in=[/interface ethernet find where name~"^dante-"] do={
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

# On the uplink, accept only replies, SSH, WinBox and WebFig. Never route traffic between the uplink and the Dante network.
/ip firewall filter
add chain=input in-interface=internet connection-state=established,related action=accept
add chain=input in-interface=internet protocol=tcp dst-port=22,80,443,8291 action=accept
add chain=input in-interface=internet action=drop
add chain=forward action=drop

# Turn off the management services that are not needed. Telnet and FTP send the password unencrypted.
/ip service
set telnet,ftp,api,api-ssl disabled=yes

# IPv6 has no firewall rules here, so turn it off.
/ipv6 settings
set disable-ipv6=yes

# Get an address, default route and DNS servers for the switch on the uplink.
/ip dhcp-client
:if ([:len [find where interface=internet]] = 0) do={ add interface=internet }

# Hardware QoS. Needs a supported Marvell Prestera switch chip, such as the one in the CRS326.
# Based on the Dante example in the MikroTik Quality of Service documentation, with automap=yes.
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
