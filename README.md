# Vesper Hub

Hub Roblox pour le mode **Prison** (map `cell-block-b` / Vesper), interface **Maclib**.
Menu complet + **Auto Play** qui joue tout seul : jobs, quetes, boutique, creusage du tunnel, anti-soupcon et ESP police.

> Script educatif / de test. A utiliser sur un compte de test, la plupart des jeux interdisent les cheats.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/eliteslaye4-sudo/VesperHub/main/VesperMenu.luau"))()
```

Ou charger le fichier [loader.luau](loader.luau).

- Touche du menu : **RightShift**
- La barre de defilement custom est a droite de chaque onglet.
- Auto-reload automatique apres un teleport / changement de serveur (`queue_on_teleport`).

## Onglet Auto — Auto Play complet

Le cycle s'enchaine tout seul :

1. **Jobs propres (anti-soupcon)**
   - Livre de la bibliotheque : va chercher le livre demande (`LibraryJobBook`), le prend, le livre au clerk → `$13` par livre (limite 3/jour).
   - Peel des patates : demarre le poste, renvoie tous les `PeelComplete` + `PeelCancel`.
2. **Quetes journalieres** : `DailyQuestRemotes` → `Snapshot`, puis `Claim` des quetes terminees (dig, uniform, escape...).
3. **Anti-soupcon** : si `Suspicion >= 25`, va bribe le garde le plus proche (`BribeGuard`, ~$25).
4. **Boutique OJ** : ouvre le shop via le PNJ `OJCashShop`, recupere le token, achete en priorite :
   soin, cuillere, truelle, perceuse, keycard, scie (selon l'argent et l'equipement).
5. **Creusage** : equipe le meilleur outil (Spook/Trowel/Drill), devisse la plaque des toilettes si besoin,
   creuse le `DigCover` de la Cellule 13 avec le compteur de swings `PrisonUtensilUse`.
6. **Escape (optionnel)** : des que `ExitOpen` passe a true, teleport vers `EscapeShore`.
7. **ESP Police** : contours rouges `Highlight` + panneau `POLICE  xx m` sur chaque garde (toujours visible a travers les murs).

Des boutons manuels permettent de lancer chaque etape seul (livre, quetes, shop, dig 20s, bribe).

## Autres onglets

- **Joueur** : vitesse, saut, saut infini, noclip, fly, teleports (cellule 13, cour, tunnel, plage, bibliotheque, banque...).
- **Argent** : auto peel, auto lecture, auto vol, auto cadeaux, auto des, lecture de l'etat.
- **Combat** : auto punch (direction serveur), auto outil.
- **Escape** : auto dig, auto escape, statuts du tunnel, teleports.
- **Divers** : anti-AFK, recapitulatif.

## Notes techniques

- Protocole jobs : `PrisonEconomy:FireServer("PeelComplete", token, i)` apres `PeelStart`.
- Livre : le prompt du bon numero est active par la camera du client → on vise le prompt, `fireproximityprompt`,
  puis livraison au `Library clerk` (`Deliver book`).
- Shop : `PrisonEconomy` envoie `Shop` + token a l'ouverture ; achat `Buy(token, sequence, kind)`
  avec `kind = EconomyConfig.itemForMap(id, mapId)`.
- Quetes : `DailyQuestRemotes.Request:InvokeServer("Snapshot" | "Claim", id)`.
- Les prompts sont declenches par `fireproximityprompt` (fallback `InputHoldBegin/End`), apres teleport + visage camera.

## Fichiers

- `VesperMenu.luau` — script principal (Maclib + Auto Play + ESP).
- `loader.luau` — mini chargeur loadstring.

## Mise a jour

Le loadstring pointe toujours vers la derniere version de `main`.
