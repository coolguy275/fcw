# HUD redesign: Tactical Field

## Design goals

- Preserve gameplay data and Helix integration; this is a client-side visual refactor, not a balance change.
- Keep the centre of the screen and weapon view unobstructed.
- Establish three priorities: character identity and sector, health/stamina/armor state, then secondary location/time details.
- Use faction color as a narrow identifier, not as the background for large areas.
- Reuse the same dark surface, muted typography, thin border and restrained accent for the player nameplate, item hover, pickup progress and weapon selector.

## Reference principles

Operation: Harsh Doorstop is a reference for broad tactical-HUD principles only. This design does not reproduce its layout or assets.

- [Steam Community gameplay capture — compass, objective markers and ammunition status](https://steamcommunity.com/app/736590): keep navigation readable and place small state indicators away from the centre.
- [Steam Community screenshot gallery](https://steamcommunity.com/app/736590/screenshots/): preserve gameplay visibility and keep most overlays compact.
- [Official roadmap](https://operationharshdoorstop.com/roadmap): the project explicitly lists reduced prominence for secondary HUD panels, outlined text for readability and ultrawide support as presentation goals.
- [Official Steam page](https://store.steampowered.com/app/736590/): source for the game and its screenshot gallery.

## HUD specification

### Layout

- **Compass:** horizontally centred at the top, approximately 24% of screen width, capped at 400 scaled pixels. A fixed centre pointer, faint frame and a short range of ticks make the current azimuth the anchor.
- **Field panel:** bottom-left with 22 scaled-pixel inset. Base footprint is approximately 350 x 176 at 1080p scale; width is capped at 43% of the screen so ultrawide and narrow windows do not produce a large overlay.
- **Identity header:** short character name at left, callsign at right; rank and role on the second line; sector and grid coordinates on the third.
- **Status rows:** silhouette on the left, three compact rows on the right — health, stamina/fatigue, armor durability/availability.
- **Secondary text:** date and in-game year in a low-contrast footer.
- **Interaction overlays:** player nameplate, item inspection, hold-E progress and weapon selection use the same near-black panel and fine outline. Faction color is limited to a narrow strip. The weapon list sits to the right of centre so the reticle remains clear.

### Palette

| Token | Hex / RGBA | Use |
| --- | --- | --- |
| HUD_BG | #090D0C at 218 alpha | Main surface |
| HUD_INNER | #101412 at 220 alpha | Identity header |
| HUD_TEXT | #E7EAE0 | Primary text |
| HUD_MUTED | #97A097 | Coordinates, metadata |
| HUD_ACCENT | #CDAE6F | Compass pointer, callsign, interaction progress |
| HP_OK | #A6BC8F | Stable health |
| HP_MID | #D5AA5B | Caution health |
| HP_LOW | #CC5B4D | Critical health / fatigue |
| STM_COLOR | #C3B789 | Stamina |
| ARMOR_COLOR | #8DABB1 | Armor condition |
| HUD_HAIRLINE | white at 25 alpha | One-pixel separators and outlines |

Faction color remains data-driven from M.sides[M.Side(client)].color, but only appears as a thin left edge. Status colors have a meaning and are not used decoratively.

### Typography and spacing

- Use the existing Roboto family, with four roles: primary 15px, secondary 11px, large value 24px, micro-label 9px at 1080p scale.
- Scale by clamp(ScrH() / 1080, 0.8, 1.3); enforce font minimums to avoid unreadable labels at low render heights and avoid oversized HUD at 4K.
- Keep 14 scaled pixels on the main panel's horizontal inset, 4px internal separation, and thin 1px rules.
- Fit long role, location and callsign strings by measured font width, with an ellipsis rather than allowing text to escape the panel.
- Maintain dark text backing with a subtle one-pixel shadow for contrast against bright scenery.

### Motion and states

- Health loss is reflected immediately; recovery fills over time at 0.65 fraction per second.
- Critical health and depleted stamina use a slow, restrained alpha pulse, not a screen-wide flash.
- The compass and ordinary bars remain static apart from the compass tape's movement with view yaw.
- The player nameplate fades with math.Approach; the same visual treatment is used for item inspection and pickup progress.
- When the character is dead, unselected, or a Helix menu is open, the main HUD stays hidden as it did before.

## Implementation map

- cl_plugin.lua
  - PLUGIN:HUDPaint(): field panel, identity, status rows, injury silhouette and footer.
  - drawCompass(): navigation tape and fixed bearing marker.
  - createHudFonts() / hudScale(): typography and resolution scaling.
  - drawFigure() / limbColor(): body-part injury state.
  - mrpNameplate hook: player hover panel.
  - PLUGIN:HUDPaintBackground(): item inspection overlay.
  - mrpPickupProgress hook: hold-E progress.
- sv_stamina.lua remains unchanged; its stm and mrpTired local variables continue to drive the visible state.
- sh_health.lua remains unchanged; M.Limb() continues to provide body-part injury values.
- cl_weaponselect.lua: compact, fading list of up to five nearby weapon/equipment choices; selection and network confirmation logic are unchanged.

## Acceptance checklist

1. Test 1280x720, 1920x1080, 2560x1440 and 3440x1440; confirm the main panel stays inside the viewport and the HUD does not balloon on ultrawide.
2. Test long and empty callsigns, long rank/role strings, absent area name, and a character with no equipped armor.
3. Confirm health loss snaps immediately, healing animates, critical health is noticeable but not distracting, and fatigue is visible at zero stamina.
4. Confirm main HUD is hidden without a character, while dead, and with Helix menus open.
5. Check item inspection, player nameplate, and hold-E pickup prompt against daylight, dark interiors and busy combat scenes.
6. Check the weapon selector while scrolling, pressing slot keys and confirming selection; verify it does not cover the crosshair.
7. Run in Garry's Mod with Helix and inspect the client console. The connector edit has not been runtime-tested in a live game server.
