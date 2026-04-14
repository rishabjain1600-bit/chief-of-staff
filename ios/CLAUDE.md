# Chief of Staff iOS — Agent Context

SwiftUI mockup app. Static data only. iOS 17+, Xcode project at `ChiefOfStaff.xcodeproj`.

---

## Before writing any code, read these files first

| File | What it contains |
| --- | --- |
| `ChiefOfStaff/Extensions/Color+Theme.swift` | All color tokens (`appBackground`, `cardSurface`, `accentAmber`, `domainCalendar`, etc.) + `Color(hex:)` init |
| `ChiefOfStaff/Extensions/View+CardStyle.swift` | All view modifiers: `eventCardStyle(domain:)`, `amberCardStyle()`, `cosCardStyle()`, `trustPromptCardStyle()`, `settingsGroupStyle()`, `pillButtonStyle(prominent:)` |
| `ChiefOfStaff/Models/MockData.swift` | `EventDomain`, `ActionLabel`, `TrustMode`, `MockEvent`, `MockConflict`, `MockDecision`, all static mock data |
| `ChiefOfStaff/Components/OrbView.swift` | `OrbState`, `OrbView`, `GradientOrb`, `WaveformView`, `ParticleView` |

Read the relevant files before writing. Don't guess at token names or modifier signatures.

---

## Design system (summary — read Color+Theme.swift for exact values)

- Background: `Color.appBackground` (#0D0D0D warm near-black)
- Cards: `Color.cardSurface` (#1A1A1A), `Color.cardElevated` (#222222)
- Primary accent: `Color.accentAmber` (#FF6B35) — amber/orange
- Card corners: 20pt everywhere
- Typography: `.system(weight: .bold, design: .rounded)` for headings · `.system(design: .monospaced).kerning(0.8)` for labels · default weight for body
- Bracket notation: `[ label ]` for active states and interactive hints — never for static titles

---

## Supabase rules (follow without exception)

1. **Never decode a partial ****`.select()`**** into a full model struct** — If you query only `"id, title"`, decode into a lightweight private struct with only those two fields. Decoding a partial response into `ParsedEvent`, `COSDecision`, or any full model will throw `keyNotFound` at runtime. Always match the struct fields exactly to the columns selected.

---

## SwiftUI rules (follow without exception)

1. **No ****`let`**** bindings inside ****`@ViewBuilder`**** closures** — move to function parameters or filter outside
2. **`formUnion([x])`** not `insert(x)` inside `withAnimation` blocks — insert returns a tuple
3. **Break complex views** into multiple small `@ViewBuilder` computed properties or functions — don't build mega-bodies
4. **`@GestureState`** for press animations, not `@State` with gesture callbacks
5. **`formUnion`**** / ****`Set<String>`** keyed by section+index for staggered card entrance animation
6. **`.toolbar(.hidden, for: .navigationBar)`** on every screen
7. **New Swift files must be registered in ****`project.pbxproj`** — add to PBXBuildFile, PBXFileReference, PBXGroup, and PBXSourcesBuildPhase. Use deterministic UUIDs (24 hex chars).

---

## Screen inventory

| File | Screen |
| --- | --- |
| `MockupNavigator.swift` | Root — single `NavigationStack { HomeView() }` |
| `Views/Home/HomeView.swift` | Sectioned scroll: trust toggle · conflicts · detected · duplicates |
| `Views/Conflicts/ConflictDetailView.swift` | Conflict resolution — CoS reasoning + add/skip |
| `Views/Conflicts/DuplicateDetailView.swift` | Duplicate confirmation — side-by-side comparison |
| `Views/Conflicts/AddEventDetailView.swift` | Detected event add — details + confirm |
| `Views/DecisionLog/DecisionLogView.swift` | Decision log — cards grouped by date |
| `Views/Settings/SettingsView.swift` | Settings — connections + trust mode toggle |
| `Components/EventCard.swift` | `EventCard` (category badge + action badge + tap hint) + `ExistingEventCard` + `TypeBadge` + `ActionBadge` |
| `Components/COSReasoningCard.swift` | CoS reasoning card with expandable text, driven by `OrbState` binding |
| `Components/OrbView.swift` | `OrbView`, `GradientOrb`, `WaveformView`, `ParticleView` |

---

## Navigation pattern

All navigation is `NavigationStack`-based with `navigationDestination`. No `TabView`. No custom tab bar. Decision Log and Settings are reached from the `···` menu on HomeView.
