# RouterOS for Dante

These scripts set up one MikroTik switch for a separate Dante audio network. The base script puts every Ethernet and SFP+ port except `ether1` on one bridge. It also runs a DHCP server that hands out no default gateway and no DNS servers. A computer with a second adapter for internet access can keep using that adapter for the internet.

`ether1` is the uplink to the office network. It gives the switch itself internet access, for example for updates. The clients on the Dante ports cannot reach the internet through the switch. They get no gateway, and the switch does not route traffic between the uplink and the Dante network.

The scripts are for the MikroTik CRS326-24G-2S+RM on RouterOS 7.x Stable. This switch has a Marvell 98DX3236 switch chip. The scripts were checked against RouterOS 7.25.3. Read the [RouterOS changelogs](https://mikrotik.com/download/changelogs) before you use another version. The scripts do not work on SwOS.

| Script | What it does |
| --- | --- |
| [dante-switch-setup.rsc](dante-switch-setup.rsc) | Runs after a configuration reset. It creates the bridge, turns on IGMP snooping and the local querier, and sets up DHCP. |
| [dante-qos-crs3xx.rsc](dante-qos-crs3xx.rsc) | Optional. Import it once after the setup to turn on hardware QoS. It needs a supported Marvell Prestera switch chip. |

| Setting | Value |
| --- | --- |
| Bridge | `bridge-dante`, with IGMP snooping and a local querier |
| Management address | `192.168.168.1/24` |
| DHCP pool | `192.168.168.101` to `192.168.168.200` |
| DHCP options 3 and 6 (gateway and DNS) | Not sent |
| Uplink | `ether1`, DHCP client |
| Open on the uplink | SSH (22), WebFig (80 and 443) and WinBox (8291) |
| Routing between uplink and Dante network | Blocked |
| IPv6 | Off |

## Install the base configuration

> [!WARNING]
> The reset deletes the current configuration and skips the automatic backup. User accounts are kept. If you might need the old configuration again, save a backup somewhere other than the switch. If the import fails, the switch can end up without a management IP address. Before you reset, make sure you can log in locally with MAC WinBox or the serial console. Both work without an IP address.

1. Connect `ether1` to the office network and a management computer to one of the other ports. Do not connect any other port to the office network. Check for other DHCP servers and IGMP queriers on the Dante network. The subnet `192.168.168.0/24` must not overlap with the office network or with another adapter on the computer. SSH, WebFig and WinBox are open to the office network, so give every user account a strong password. WebFig on port 80 sends the password unencrypted. Port 443 only works after you enable the `www-ssl` service with a certificate.

2. In WinBox, upload the base script under Files. Use the `flash` folder if the switch has one. Then check the model, the RouterOS version, the number of interfaces and the full path of the file.

   ```routeros
   /system resource print
   /interface ethernet switch print detail
   /interface ethernet print count-only
   /file print detail
   ```

3. If the file is listed as `flash/dante-switch-setup.rsc`, run the command below. If not, change the path first. Confirm the reset and wait for the switch to restart. The script first waits 15 seconds for the interfaces to appear.

   ```routeros
   /system reset-configuration no-defaults=yes skip-backup=yes keep-users=yes run-after-reset=flash/dante-switch-setup.rsc
   ```

4. Renew the DHCP lease on the management computer and connect to `192.168.168.1`. From the office network, use the address that `ether1` got from the office DHCP server. If you get no lease, set an unused static address such as `192.168.168.2/24` with no gateway. If the setup failed, look at the log and the current configuration before you change anything. Running the script again on a half-finished configuration can create duplicate entries or stop the import.

## Check the switch before you go on air

```routeros
/log print where message~"run-after-reset|script|dhcp"
/interface bridge print detail
/interface bridge port print without-paging
/interface bridge port print count-only where bridge=bridge-dante
/ip address print
/ip dhcp-server network print detail
/ip dhcp-server lease print
/interface bridge mdb print detail
/ip dhcp-client print detail
/ip firewall filter print stats
/system package update check-for-updates
```

- The CRS326-24G-2S+RM should have 25 bridge ports, including both SFP+ ports. `ether1` is not one of them. Active physical ports should show the `H` flag. The setting `hw=yes` on its own does not prove that hardware offloading works.
- Check the IPv4 address and subnet mask of the Dante adapter. The lease should give no gateway and no DNS servers. Pick the right adapter in Dante Virtual Soundcard. Turn off Energy Efficient Ethernet (EEE) in the adapter driver if it has that option.
- Run Wireshark on a receiving computer and look for IGMP queries and membership reports. On 7.25.3 the queries come from `192.168.168.1`. The bridge monitor can show `igmp-querier: none` even while the local querier sends queries.
- `ether1` should be `bound` with an address from the office network. The update check should reach the MikroTik server.
- In Dante Controller, check that the devices stay visible, the clock stays in sync and the audio has no dropouts. Test for at least ten minutes with the stream load you expect. Do it again after you reconnect a receiver.

Once the 98DX3236 sees a querier, it can block unknown multicast. Addresses in `224.0.0.0/24` are an exception, and mDNS (`224.0.0.251`) is in that range. Dante PTP (`224.0.1.129` to `224.0.1.132`) and multicast audio are outside it. So check the multicast database (MDB) for the right receiver ports, even when every device shows up in Dante Controller.

## Optional hardware QoS

On a dedicated Dante network where every link is gigabit, you usually do not need QoS. Audinate requires QoS when the network has 100 Mbps devices, or a mix of 100 Mbps and gigabit links. On every port, this script trusts the DSCP values that the packets already carry. Dante Virtual Soundcard does not set DSCP values itself.

| Traffic | DSCP | Transmit queue |
| --- | ---: | --- |
| Time-critical PTP events | 56 | 7, sent first |
| Marked audio and other PTP traffic | 46 | 5, sent next |

The script relies on the automatic DSCP mapping in RouterOS (`automap=yes`), so start from the default QoS configuration. Upload the script, check the file path and import it once.

```routeros
/import flash/dante-qos-crs3xx.rsc
```

Then check the profiles, mappings and queues. Replace `ether2` with the port that goes to the receiver.

```routeros
/interface ethernet switch print detail
/interface ethernet switch qos profile print detail
/interface ethernet switch qos map ip print detail
/interface ethernet switch qos tx-manager queue print detail
/interface ethernet switch qos port print detail
/interface ethernet switch qos port print stats where name=ether2
```

On 7.25.3 you should see `qos-hw-offloading=yes`, `trust-l3=keep` and `strict-priority` on traffic classes 7 and 5. Read the counters twice while a hardware Dante device is sending. As packets leave the port, `tx-queue7-packet` should go up for DSCP 56 and `tx-queue5-packet` for DSCP 46.

## What was tested

The base script was tested on RouterOS CHR 7.25.3 in QEMU with four virtual Ethernet interfaces. It ran both as a normal import and through `run-after-reset`. All four interfaces joined the bridge. DHCP offers and acknowledgments left out options 3 and 6, even when the client asked for them. Packet captures showed IGMP queries. They also showed that the bridge did not flood test multicast traffic to all ports.

CHR has no Marvell switch chip. Hardware offloading, the QoS import and audio with real Dante devices are still unverified on the CRS326.

## References

MikroTik:

- [Configuration management](https://manual.mikrotik.com/docs/getting-started/configuration-management/)
- [Bridge IGMP/MLD snooping](https://manual.mikrotik.com/docs/bridging-and-switching/user-guides/bridge-igmp-mld-snooping/)
- [Quality of Service](https://manual.mikrotik.com/docs/bridging-and-switching/quality-of-service/), with the Dante example this QoS script is based on

Audinate:

- [What do network administrators need to know about Dante?](https://support.getdante.com/hc/en-gb/articles/6530356477599-What-do-network-administrators-need-to-know-about-Dante)
- [Recommended IGMP snooping configuration for Dante](https://support.getdante.com/hc/en-gb/articles/6164509527327-Recommended-IGMP-snooping-configuration-for-Dante)
- [How does Dante use DSCP/Diffserv priority values when configuring QoS?](https://support.getdante.com/hc/en-gb/articles/5508296234399-How-does-Dante-use-DSCP-Diffserv-priority-values-when-configuring-QoS)
