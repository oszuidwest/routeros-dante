# RouterOS for Dante

Configure a single MikroTik switch for an isolated Dante audio network. The base script puts all Ethernet and SFP+ ports on one bridge and runs a DHCP server without advertising a default gateway or DNS servers. A computer with a separate internet adapter can keep using that adapter for internet access.

The target is a **MikroTik CRS326-24G-2S+RM** with a Marvell 98DX3236 switch chip running RouterOS 7.x Stable. The scripts were reviewed for **7.25.3**. Check the [RouterOS changelogs](https://mikrotik.com/download/changelogs) before using a different release. These scripts do not run on SwOS.

| Script | Purpose |
| --- | --- |
| [dante-switch-setup.rsc](dante-switch-setup.rsc) | Run after a configuration reset to create the bridge, enable IGMP snooping and the local querier, and configure DHCP. |
| [dante-qos-crs3xx.rsc](dante-qos-crs3xx.rsc) | Import once after setup to enable hardware QoS on a supported Marvell Prestera switch chip. |

| Setting | Value |
| --- | --- |
| Bridge | `bridge-dante` with IGMP snooping and a local querier |
| Management address | `192.168.168.1/24` |
| DHCP pool | `192.168.168.101` through `192.168.168.200` |
| DHCP options 3 and 6 | Both omitted |

## Install the base configuration

> [!WARNING]
> The reset command erases the existing configuration and skips the automatic backup. It preserves user accounts. Save a backup off the switch if you need to restore the previous configuration. A failed import can leave the switch without a management IP address. Verify that you can log in locally through MAC WinBox or the serial console before resetting.

1. Connect a management computer directly to the switch. Keep the audio network isolated from the office network. The scripts configure no WAN port or firewall. Check for other DHCP servers or IGMP queriers and make sure the subnet does not overlap with another adapter on the computer.

2. Upload the base script through **Files** in WinBox. Use the `flash` directory if it exists. Verify the model, RouterOS version, interface count and full file path.

   ```routeros
   /system resource print
   /interface ethernet switch print detail
   /interface ethernet print count-only
   /file print detail
   ```

3. Use the command below if the file is listed as `flash/dante-switch-setup.rsc`. Otherwise, adjust the path first. Confirm the reset and wait for the switch to restart. The script waits 15 seconds for the interfaces to appear.

   ```routeros
   /system reset-configuration no-defaults=yes skip-backup=yes keep-users=yes run-after-reset=flash/dante-switch-setup.rsc
   ```

4. Renew the management computer’s DHCP lease and connect to `192.168.168.1`. If DHCP is unavailable, try an unused static address such as `192.168.168.2/24` with no gateway. If setup failed, inspect the log and current configuration before making changes. Running the script again over a partial configuration may cause duplicate entries or stop the import.

## Verify the switch before going on air

```routeros
/log print where message~"run-after-reset|script|dhcp"
/interface bridge print detail
/interface bridge port print without-paging
/interface bridge port print count-only where bridge=bridge-dante
/ip address print
/ip dhcp-server network print detail
/ip dhcp-server lease print
/interface bridge mdb print detail
```

- **Ports** — Expect 26 bridge ports on the CRS326-24G-2S+RM, including both SFP+ interfaces. Look for the `H` flag on active physical ports. The `hw=yes` setting alone does not confirm that hardware offloading is active.
- **DHCP** — Check the Dante adapter’s IPv4 address and subnet mask. Verify that the lease supplies no gateway or DNS servers. Select the correct adapter in Dante Virtual Soundcard and disable Energy Efficient Ethernet (EEE) in the adapter driver if available.
- **Multicast** — Use Wireshark on a receiving computer to check for IGMP queries and membership reports. On 7.25.3, expect queries from `192.168.168.1`. The bridge monitor may show `igmp-querier: none` while the local querier is sending queries.
- **Clock and audio** — In Dante Controller, check that devices remain visible, the clock stays synchronized and audio runs without dropouts. Test for at least ten minutes with the expected stream load. Repeat after reconnecting a receiver.

The 98DX3236 can block unknown multicast once it detects a querier. The exception for `224.0.0.0/24` covers mDNS (`224.0.0.251`). Dante PTP (`224.0.1.129` through `224.0.1.132`) and multicast audio use addresses outside that range. Check the multicast database (MDB) for the expected receiver ports even if all devices appear in Dante Controller.

## Optional hardware QoS

QoS is generally optional on a dedicated, all-gigabit Dante audio network. Audinate requires QoS for networks with 100 Mbps devices or mixed 100 Mbps and gigabit links. This script trusts existing DSCP markings on every port. Dante Virtual Soundcard does not apply DSCP markings itself.

| Traffic | DSCP | Transmit queue |
| --- | ---: | --- |
| Time-critical PTP events | 56 | 7, served first |
| Marked audio and other PTP traffic | 46 | 5, served next |

The script uses RouterOS automatic DSCP mappings (`automap=yes`). Start with the default QoS configuration. Upload the script, verify the file path and import it once.

```routeros
/import flash/dante-qos-crs3xx.rsc
```

Check the profiles, mappings and queues. Replace `ether2` with the egress port connected to the receiver.

```routeros
/interface ethernet switch print detail
/interface ethernet switch qos profile print detail
/interface ethernet switch qos map ip print detail
/interface ethernet switch qos tx-manager queue print detail
/interface ethernet switch qos port print detail
/interface ethernet switch qos port print stats where name=ether2
```

On 7.25.3, expect `qos-hw-offloading=yes`, `trust-l3=keep` and `strict-priority` for traffic classes 7 and 5. Read the counters twice while a hardware transmitter is active. The `tx-queue7-packet` and `tx-queue5-packet` counters should increase as packets with the corresponding markings leave the port.

## Test coverage

The base script was tested on RouterOS CHR 7.25.3 in QEMU with four virtual Ethernet interfaces, both as a direct import and through `run-after-reset`. All four interfaces joined the bridge. DHCP offers and acknowledgments omitted options 3 and 6 even when the client explicitly requested them. Packet captures confirmed IGMP queries and selective forwarding of synthetic multicast traffic.

CHR has no Marvell switch chip. Hardware offloading, the QoS import and audio with physical Dante devices remain unverified on the CRS326.

## References

- MikroTik · [Configuration management](https://manual.mikrotik.com/docs/getting-started/configuration-management/), [IGMP snooping](https://manual.mikrotik.com/docs/bridging-and-switching/user-guides/bridge-igmp-mld-snooping/) and [QoS for Dante](https://manual.mikrotik.com/docs/bridging-and-switching/quality-of-service/)
- Audinate · [Network requirements](https://support.getdante.com/hc/en-gb/articles/6530356477599-What-do-network-administrators-need-to-know-about-Dante), [IGMP recommendations](https://support.getdante.com/hc/en-gb/articles/6164509527327-Recommended-IGMP-snooping-configuration-for-Dante) and [DSCP markings](https://support.getdante.com/hc/en-gb/articles/5508296234399-How-does-Dante-use-DSCP-Diffserv-priority-values-when-configuring-QoS)
