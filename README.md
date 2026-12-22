# RouterOS voor Dante

Twee RouterOS-scripts voor één MikroTik-switch in een geïsoleerd Dante-audionetwerk. Alle Ethernet- en SFP+-poorten komen in dezelfde bridge. De switch deelt IPv4-adressen uit zonder gateway of DNS, zodat een pc met een aparte internetadapter daarvoor zijn bestaande verbinding kan blijven gebruiken.

Doelmodel is de **CRS326-24G-2S+RM** met Marvell 98DX3236 en RouterOS 7.x Stable. De scripts zijn beoordeeld voor **7.25.3**. Controleer bij andere versies de [RouterOS-changelogs](https://mikrotik.com/download/changelogs). De scripts werken niet onder SwOS.

| Bestand | Gebruik |
| --- | --- |
| [dante-switch-setup.rsc](dante-switch-setup.rsc) | Basisconfiguratie via `run-after-reset`. Maakt de bridge, IGMP-querier en DHCP-server aan. |
| [dante-qos-crs3xx.rsc](dante-qos-crs3xx.rsc) | Optionele, eenmalige import voor hardware-QoS op een geschikte Marvell Prestera-chip. |

| Instelling | Waarde |
| --- | --- |
| Bridge | `bridge-dante` met IGMP-snooping en lokale querier |
| Beheeradres | `192.168.168.1/24` |
| DHCP-pool | `192.168.168.101` t/m `192.168.168.200` |
| DHCP-opties 3 en 6 | Beide afwezig |

## Basis installeren

> [!WARNING]
> Het resetcommando wist de bestaande configuratie en slaat de automatische back-up over. Gebruikers blijven behouden. Maak vooraf een externe back-up als je terug wilt kunnen. Een fout tijdens de import kan de switch zonder beheeradres achterlaten. Zorg dat je lokaal via MAC-WinBox of de seriële console kunt inloggen.

1. Sluit een beheercomputer rechtstreeks aan. Houd het audionetwerk gescheiden van het bedrijfsnetwerk. De switch krijgt geen aparte WAN-poort of firewall. Controleer dat er geen andere DHCP-server of IGMP-querier actief is en dat het subnet niet overlapt met dat van een tweede netwerkkaart.
2. Upload het basisscript via **Files** in WinBox. Gebruik de map `flash` als die bestaat. Controleer het model, de versie, de poorten en het volledige bestandspad.

   ```routeros
   /system resource print
   /interface ethernet switch print detail
   /interface ethernet print count-only
   /file print detail
   ```

3. Voer de volgende opdracht uit als het bestand inderdaad op `flash/dante-switch-setup.rsc` staat. Pas anders het pad aan. Bevestig de reset en wacht tot de switch opnieuw is gestart. Het script wacht bij het opstarten 15 seconden op de interfaces.

   ```routeros
   /system reset-configuration no-defaults=yes skip-backup=yes keep-users=yes run-after-reset=flash/dante-switch-setup.rsc
   ```

4. Vernieuw de DHCP-lease van de beheercomputer en verbind met `192.168.168.1`. Werkt DHCP nog niet, probeer dan een vrij adres zoals `192.168.168.2/24` zonder gateway. Controleer bij problemen eerst de log en de bestaande configuratie. Importeer het script niet opnieuw over een gedeeltelijke installatie.

## Controleren vóór gebruik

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

- **Poorten** — Verwacht op de CRS326-24G-2S+RM 26 bridgepoorten, inclusief de twee SFP+-interfaces. Controleer de vlag `H` op actieve fysieke poorten. De instelling `hw=yes` alleen bewijst geen actieve hardware offload.
- **DHCP** — Controleer op de Dante-adapter het adres, subnetmasker en de afwezigheid van gateway en DNS. Selecteer in Dante Virtual Soundcard de juiste netwerkkaart en schakel daar Energy Efficient Ethernet (EEE) uit als het stuurprogramma die instelling biedt.
- **Multicast** — Controleer op een ontvangende pc met Wireshark of IGMP-query’s en antwoorden zichtbaar zijn. Op 7.25.3 verwachten we query’s vanaf `192.168.168.1`. De bridgemonitor kan `igmp-querier: none` tonen terwijl de eigen querier werkt.
- **Klok en audio** — Controleer in Dante Controller of apparaten zichtbaar blijven, de klok stabiel blijft en audio zonder uitval doorloopt. Test ten minste tien minuten met de beoogde streams en herhaal na het opnieuw aansluiten van een ontvanger.

De 98DX3236 kan onbekende multicast blokkeren zodra een querier actief is. mDNS (`224.0.0.251`) valt binnen de uitzondering voor `224.0.0.0/24`. Dante PTP (`224.0.1.129–132`) en multicastaudio vallen erbuiten. Controleer daarom de groepslidmaatschappen in de multicastdatabase (MDB), ook wanneer alle apparaten zichtbaar zijn.

## Optionele QoS

Bij uitsluitend gigabitverbindingen voor Dante-audio is QoS doorgaans optioneel. Bij 100 Mbit/s of gemengde snelheden adviseert Audinate QoS te gebruiken. Het script vertrouwt bestaande DSCP-markeringen op alle poorten. Dante Virtual Soundcard brengt zelf geen DSCP-markeringen aan.

| Verkeer | DSCP | Verzendwachtrij |
| --- | ---: | --- |
| Tijdkritische PTP-events | 56 | 7, hoogste prioriteit |
| Gemarkeerde audio en overige PTP | 46 | 5, daarna |

Het script gebruikt de automatische DSCP-koppelingen van RouterOS (`automap=yes`). Upload het bestand en importeer het één keer op een schone QoS-configuratie. Controleer ook hier het pad.

```routeros
/import flash/dante-qos-crs3xx.rsc
```

Controleer de profielen, koppelingen en wachtrijen. Vervang `ether2` door de uitgaande poort naar de ontvanger.

```routeros
/interface ethernet switch print detail
/interface ethernet switch qos profile print detail
/interface ethernet switch qos map ip print detail
/interface ethernet switch qos tx-manager queue print detail
/interface ethernet switch qos port print detail
/interface ethernet switch qos port print stats where name=ether2
```

Verwacht op 7.25.3 `qos-hw-offloading=yes`, `trust-l3=keep` en `strict-priority` voor klasse 7 en 5. Meet tweemaal tijdens verkeer van een hardwarezender. De tellers `tx-queue7-packet` en `tx-queue5-packet` horen op te lopen als de bijbehorende gemarkeerde pakketten die poort verlaten.

## Teststatus

Het basisscript is op RouterOS CHR 7.25.3 in QEMU getest met vier virtuele netwerkkaarten, zowel via losse import als via `run-after-reset`. Alle vier de poorten kwamen in de bridge. In DHCP OFFER en ACK ontbraken opties 3 en 6, ook toen de client er expliciet om vroeg. IGMP-query’s en selectieve doorgifte van synthetisch multicastverkeer zijn in pakketcaptures gecontroleerd.

CHR heeft geen Marvell-switchchip. Hardware offload, de QoS-import en audio met echte Dante-apparatuur zijn nog niet op de fysieke CRS326 getest.

## Documentatie

- MikroTik · [Configuratiebeheer](https://manual.mikrotik.com/docs/getting-started/configuration-management/), [IGMP-snooping](https://manual.mikrotik.com/docs/bridging-and-switching/user-guides/bridge-igmp-mld-snooping/) en [QoS met Dante](https://manual.mikrotik.com/docs/bridging-and-switching/quality-of-service/)
- Audinate · [Netwerkvereisten](https://support.getdante.com/hc/en-gb/articles/6530356477599-What-do-network-administrators-need-to-know-about-Dante), [IGMP](https://support.getdante.com/hc/en-gb/articles/6164509527327-Recommended-IGMP-snooping-configuration-for-Dante) en [DSCP-markeringen](https://support.getdante.com/hc/en-gb/articles/5508296234399-How-does-Dante-use-DSCP-Diffserv-priority-values-when-configuring-QoS)
