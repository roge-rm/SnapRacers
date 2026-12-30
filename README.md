# SnapRacers

SnapRacers is a physics-based kart racing game I put together for my son. Build a kart from blocks, change the parts and race it. Every part adds weight, drag or power. Crashes knock parts off, and reset puts them back with a short slowdown.

You can race the AI, play with a friend on a split screen or race online. There are 24 Grand Prix cups and 96 courses, and you can make your own courses and cups. It needs Android 8.1 or newer, or you can play it in a browser.

---

## Screenshots

<table>
  <tr>
    <td align="center"><img src="screenshots/race.png" width="400" height="185" alt="A bike in the pack at Drawbridge Dash in the Harbour Cup, steering with the buttons"></td>
    <td align="center"><img src="screenshots/moon.png" width="400" height="185" alt="A bike in the air in low gravity at Lunar Leap in the Moon Cup, steering with the stick"></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/coaster.png" width="400" height="185" alt="Coming up to the loop at Rollercoaster Rush"></td>
    <td align="center"><img src="screenshots/volcano.png" width="400" height="185" alt="Lava in the crater beside the road at Basalt Bluffs in the Volcano Cup"></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/fair.png" width="400" height="185" alt="Up the wall ride round the Waltzer at Waltzer Whirl, by the Ferris wheel"></td>
    <td align="center"><img src="screenshots/split.png" width="400" height="185" alt="Two players on a split screen under the aurora at Aurora Avenue, one with buttons and one with the stick"></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/garage.png" width="400" height="185" alt="A fire truck in the garage"></td>
    <td align="center"><img src="screenshots/driver.png" width="400" height="185" alt="Picking a driver's hair in the driver editor"></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/cups.png" width="400" height="185" alt="The World cups page"></td>
    <td align="center"><img src="screenshots/editor.png" width="400" height="185" alt="Helter Skelter in the track editor, with its rides and stalls"></td>
  </tr>
</table>

---

## Installing

Add [my F-Droid repo](https://hunke.ws/fdroid/repo?fingerprint=80438B253C257BCCE05CDCB9E3AC9B6174C2250659962B14FCBE7F32FD42D53E), then search for SnapRacers. F-Droid will offer new versions as updates and pick the right build for your phone.

You can also get an APK from [Releases](https://github.com/roge-rm/SnapRacers/releases). Use the usual APK, or the one marked `32bit` for older phones and tablets. Both need Android 8.1 or newer. Very slow tablets like the Fire HD 8 run it at about 5 fps, which is too slow to race, so they aren't supported.

### On a computer

Get these from [Releases](https://github.com/roge-rm/SnapRacers/releases):

- `snapracers-V-x86_64.AppImage` and `snapracers-V-aarch64.AppImage` run on most Linux desktops. Mark the file executable and open it.
- `snapracers_V_amd64.deb` and `snapracers_V_arm64.deb` are for Debian, Ubuntu and Raspberry Pi OS.
- `snapracers-V-setup.exe` installs on 64-bit Windows 10 and 11 for your user only, with a Start menu entry. `snapracers-V-windows-x64.zip` is the same game to unzip and run.
- `SHA256SUMS` has a checksum for each file.

On Debian 13, Ubuntu 24.04 and newer, and Raspberry Pi OS (64-bit), you can also use [my apt repo](https://hunke.ws/apt/). Run these once:

```sh
sudo curl -fsSLo /etc/apt/keyrings/hunke.asc https://hunke.ws/apt/hunke.asc
echo "deb [signed-by=/etc/apt/keyrings/hunke.asc] https://hunke.ws/apt stable main" | sudo tee /etc/apt/sources.list.d/hunke.list
sudo apt update
sudo apt install snapracers
```

It updates with the rest of the system.

### Steam Deck

Use the x86_64 AppImage. In Desktop Mode, download it, right-click it and turn on **Is executable** under **Properties › Permissions**. Then add it to Steam with **Add a Non-Steam Game**, so it's in your library in Game Mode. It runs full screen there, and in a window in Desktop Mode. The touch controls come up when you touch the screen.

## Playing in a browser

[Play SnapRacers](https://play.hunke.ws/snapracers/) in a browser with WebGL 2. Your karts, drivers, courses and records are saved in that browser. Two players can share a keyboard or use controllers. To race online from the browser, join a dedicated server.

## Racing

On the welcome screen, tap **Race now** to drive Kart Kid at Peach Pit on Easy in clear daylight. Later you can tap the course photo on the main menu or under **Single player** for a quick race on one of the four Baseplate courses. Your usual kart, difficulty and weather settings stay as you left them.

Grand Prix has 24 cups of four races, with points and trophies, on two pages: Classic cups and World cups. Turn the page with the arrows by the title, a swipe or LB and RB. A third page has your own cups. From the second race on, the leader starts at the back. Finish in the top three for a gold, silver or bronze trophy, kept separately for each difficulty. Reverse, mirrored and both have three extra marks on each difficulty medal. You can also make cups of 2 to 8 races from any courses. The cup editor saves a draft as you go. When you come back, choose **Resume** or **Discard draft**.

Single race is one race against the AI, time trial keeps your best times and practice lets you drive on your own for as long as you like. In a time trial a see-through kart drives your best lap, which you can turn off under Ghost in Race options.

Choose **Weekly challenge** in **Single player** to race the same course with the same kart and driver as everyone else. The race changes every Monday at midnight UTC. You can check this week's times and last week's results.

Online challenges are off by default. Choose **Post time** after a race to share your time and racing name. You can choose a name before your first post or under **Settings** › **Player** › **Racing name**. Try **Random** for a suggestion. Names are unique, even with different capital letters or extra spaces. You can change yours every seven days. Both boards show the new name.

To move your name and times to another device, choose **Get recovery code** under **Racing name**. Keep the code private. Choose **Use code** on the new device and enter it once. This transfers access from the old device. Save a code before reinstalling the game.

The server releases your name after 90 days of inactivity. **Remove my times** releases it straight away and clears both boards of your times. Switching off online challenges leaves your posted times public. Your local records stay on your device.

There are four AI levels, from Easy drivers who wait for you and make mistakes to Expert drivers who drive on the limit. They use all 15 power-ups, choosing when to boost, attack, repair or protect themselves, and wait for an active boost or protection to finish before using another of the same kind. Higher levels react sooner and judge moving targets and threats further ahead.

AI drivers watch karts ahead and behind, allowing for their weight, braking distance and the room to pass. Easy and Normal try for clean passes. Hard and Expert can hold a contested line when their kart is heavier and its body or a shield protects the wheels.

Two players can race one course or a whole Grand Prix under **Multiplayer** › **On this device**. Choose **Online** to race people on other devices. On a phone you can play side by side in landscape, or face to face in portrait with the phone flat between you. Each player picks a kart and enters their name.

There are seven camera views: close chase, far chase, first person, hood, bumper, overhead and TV cameras beside the track. Hold look back to see behind you. First person, hood and bumper have a small rear-view mirror at the top when one person plays on the device, including online races and test drives. Hold the change-view button for half a second to turn it off or on, or tap to change view. The mirror setting is kept for next time. After the finish the AI keeps driving your kart. The camera circles it for a moment, then follows behind. Results slide in after two seconds, beside the kart on a wide screen or below it on a smaller one.

If two or more AI drivers are still racing, tap the button below the results to see their places. The cup standings show how many places each driver gained or lost.

To slide, hold the gas and brake together while steering. On a touch screen you can slide your thumb from GO down onto the brake and back up. Keep the gas on and steer into the bend to hold the slide, then straighten up to grip again. Smoke comes off the drive wheels, and sparks show the turbo charging in blue, then orange, then purple. Hold it for at least half a second and straighten up with the gas still on for a turbo. A longer slide gives a longer turbo, up to one and a half seconds, but loses more speed.

Turn on Automatic GO in Settings or the race menu and the kart drives forward by itself, so you only steer and brake.

Grass and sand slow you down, and a slide ends as soon as a wheel leaves the road. Sand slows you more than grass. If you get stuck or lose parts, reset puts you upright and repairs the kart. You slow down briefly and go through other karts for one second.

After the last race of a Grand Prix, the top three stand on a podium by the start line, with their karts parked in front. The winner holds up the trophy, and the cup standings come up over it. Online everyone sees the podium. A skip button in the top left leaves it early.

Tap your place in the top corner, or press Start on a controller, to open the race menu. It pauses a race on your own or in split screen, where either player can carry on. Online the race keeps going while your menu is open.

### Power-ups

Once you cross the start line, drive through a gold stud to get a power-up. You can hold two at once, one on each gadget button. Karts further back have a better chance of getting a strong one.

Race options on the cup screen sets the weather, time of day and items. Pick All items, No items or Some items to choose which power-ups turn up.

| Power-up | What it does |
|---|---|
| Turbos | A short boost, a longer boost or three boosts to use separately. |
| Tow rope | Pulls you behind the kart ahead for three seconds, then lets go with a burst. |
| Bricks and traps | Drop bricks, a wall, marbles or spikes behind you. Bricks and marbles spread across most of the road. Marbles lay a long trail that slows you and leaves your tires slippery for a few seconds. Spikes slow karts and pop a tire. |
| Shockwave | Shoves nearby karts away and knocks parts off the closest ones. Marbles, spike traps, cannonballs and homing bricks are knocked away too. |
| Cannonball | Fires ahead, knocks three parts off the kart it hits and shoves it. A shield keeps the parts on but still lets it be shoved. |
| Homing brick | Follows the road to the kart ahead and knocks one part off, most often a wheel. A ring closes with each warning beep on the target driver's screen. |
| Shield | Protects your parts for four seconds. It pushes brick walls, dropped bricks, marbles and spikes aside, and they stay where they land. |
| Repair kit | Puts back your lost parts without the reset slowdown, then gives a short boost. With nothing to repair it's a turbo. |
| Ghost | Lets you pass through karts, bricks and traps for three seconds. |
| Lightning | Strikes every kart ahead, taking a quarter of their speed and slowing them for four seconds, and gives you a short boost. |

## The garage

Drag a part from the drawer onto the kart. It snaps on where its studs, clips, pins or axles fit, and dots show the places it can go. Tap a part to move, turn, flip, slide, copy or delete it. Mirror builds on both sides at once, and you can paint each part in sixteen brick colours.

Select an installed wheel to set its suspension to Soft, Medium or Hard. Medium is the default. Press S or LB/RB to change it. With Mirror on, the opposite wheel changes too. The setting stays with the wheel when you move, copy or save it, and you can undo it.

Undo and redo changes, save as many karts as you like or start from a stock kart. The card in the corner shows speed, pull, cornering, control, off-road grip, weight and drag, and how a part would change them while you hold it. The wind button shows where the drag comes from.

Test drive takes your kart onto a short course with jumps, a raised bridge and drop, a chicane and a loop. Falling off or wandering too far puts you back on the road. A reset near the loop puts you further back for another run at it.

### Parts

There are 377 parts.

| Parts | What's there |
|---|---|
| Plates | Small plates, long and wide chassis plates with or without side mounts, smooth tiles, grilles, wedges and centred jumpers. |
| Bricks | Plain and round bricks, brackets, opposite side studs, race numbers, headlights and ballast. |
| Curves | Slopes, arches, fenders, fairings, hoods, cabs, dragster bodies and scoops. |
| Rods & joints | Bars, clips, beams, pins, axles, hinges and ball joints. |
| Wheels | Kart, truck, dragster, quad, scooter and motorbike wheels, from tiny to monster truck size. |
| Engines | Gasoline and electric engines, a diesel, V8s, a jet and pedals. Each sounds different. |
| Cockpit | Seats, steering, windshields, lights, mirrors, cages, exhausts and accessories. |
| Bikes | Frames, forks, bodywork, saddles, tanks, footpegs and fairings for bikes, trikes and quads. |
| Wings | Front and rear wings, splitters, spoilers, diffusers and winglets. |

Choose **Bike starter** from the garage menu to begin with a rideable road bike. The Bikes drawer groups parts by type. Stock and modular forks share a two-stud mount. Forks put the axle at different heights, so check that the two tires sit level when you mix parts. The Small engine and Electric motor fit the lower deck. Use a 2×2 jumper plate to centre a Micro engine there.

Brackets and side studs hold panels sideways or below a deck. Jumpers offset a part by half a stud, and compact hole bricks hold pins and axles. The brick with a race number is in Bricks.

You can use more than one engine. Micro engines fit small gaps, larger gasoline engines put more power in one part and electric motors pull hardest at low speed. Extra engines add weight as well as power.

Slick tires grip the road best, knobby tires handle dirt and grass, studded tires help on ice and balloon tires handle sand and curbs. Skinny wheels roll further.

The kart's shape decides its drag. Flat faces catch the wind, slopes and nose cones let it past, and fairings help around open wheels. A windshield shelters the driver. Lying down keeps the driver out of the wind too, but slows their steering. Put the steering close to the seat, the further they reach the slower their hands move.

### Stock vehicles

You can pick any of the 40 stock vehicles before a race, even while your garage kart is unfinished. The bars on the kart picker compare your choice with the previous kart. The AI picks a stock vehicle at random for a race or a whole Grand Prix. Their lap times are within about ten percent of each other overall.

| Vehicle | How it drives |
|---|---|
| Kart Kid | A light little go-kart with the engine beside the seat. Easy to learn on. |
| Redline | A formula racer with open wheels and wings. Quick through fast corners. |
| Big Block | A heavy muscle car with a big engine. Slow to get going, then quick. |
| Oval Ace | A stock car with a roof and a rear spoiler. Steady and easy to drive. |
| Gravel Rat | A rally car with knobby tires and four lamps. Good on dirt and gravel. |
| Night Shift | An endurance racer with the driver lying under a canopy. Fast and smooth. |
| Quarter Mile | A dragster with a blower V8 and huge slicks. Fast on straights, slow in corners. |
| Flathead | A hot rod with a blower V8. Plenty of pull and a handful to drive. |
| Sandhopper | A dune buggy with a roll cage. Good on sand and grass. |
| Volt | An electric racer with wings. Quick off the line and easy to drive. |
| Shifter | A tiny sprint kart on soft slicks. Nothing corners faster, but it's slow on the straights. |
| Dirt Wing | A sprint car with a huge wing on top. Brilliant on dirt, a bit twitchy on asphalt. |
| Hot Hatch | A little rally hatchback on knobby tires. Grips on road, dirt or grass. |
| Long Lap | A long endurance racer under a bubble. The fastest down a long straight, heavy in the tight stuff. |
| Dune Bug | A light beach buggy. Bounces about on the road and floats over sand and grass. |
| Crusher | A tall monster truck. Rolls over bumps but needs care in corners. |
| Long Haul | A big rig without a trailer. Slow to start and stop, and shoves other karts about. |
| Desert Pro | A desert racer on big knobby tires. Good on rough ground and the road. |
| Six Pack | A truck with two rear axles. Plenty of grip but slow to turn. |
| Tow Boss | A tow truck with a boom and hook. Heavy and tough, and barges through a crowd. |
| Rock Crawler | A rock crawler on huge wheels. Slow, but doesn't care what's under it. |
| Fire Chief | A short fire engine with a ladder. Strong off the line and steady once going. |
| Streak | A low superbike with fairings. Fast, but gets knocked about and takes bends wider than a kart. |
| Scrambler | A dirt bike. Good on grass and bumps, slower to turn on asphalt. |
| Zippy | A little scooter. Quick off the line, with a low top speed. |
| Long Fork | A chopper with a long fork. Fast on straights but slow to turn. |
| Ton Up | A café racer. Quick on smooth road, and its treaded tires keep it going in the wet. |
| Curb Hopper | A supermoto. Good on a bit of everything and easy to flick about. |
| Spark | An electric bike. Loads of pull, but not much top speed. |
| Twin Nose | A trike with two front wheels. Leans into bends and corners nearly like a kart. |
| Sunday Trike | A chopper trike with a rounded rear body. Steady but slow to turn. |
| Tiddler | A little electric trike with a rear box. Slow, steady and easy to drive. |
| Arrowhead | A sports trike with two wide front wheels. Low, steady and holds a bend well. |
| Tuk Tuk | A little delivery trike with a canopy. Slow, but nips round corners. |
| Zipper | A sport quad. Corners flat and handles grass well. |
| Mudlark | A tall quad on big knobby wheels. Good off the road, slow on asphalt. |
| Flat Track | A low racing quad on wide wheels. Sharp in bends, with little grip on grass. |
| Dust Devil | A long sport quad, the fastest of the quads. Sits flat in bends and doesn't mind dirt. |
| Pip | A kids' mini quad. Turns on the spot, but there isn't much to it on the straights. |
| Bogtrotter | A six wheel farm quad. Slow, but grips on anything. |

## Drivers

Build a driver from a face, hair, facial hair, headgear, neckwear, a torso, a back piece, arms and legs. There are at least twenty choices for each, and you can change their colours. Heavier clothes and accessories make a heavier driver and a steadier kart. The seven AI drivers use the same parts.

The file menu lets you save, load and rename drivers or start a new one. Load offers your saved drivers and stock drivers to change.

The figures blink and look at nearby karts. The winner throws their fists in the air. On the driver screen they look around, wave and hop when you try a new part.

## Courses

The 96 courses are mostly based on real circuits, with laps of 1.6 to 2.1 km. They're built from track pieces on a grid, with hills, jumps, bridges, loops and corkscrews. The road is wide enough for three karts through a bend.

| Cup | Courses |
|---|---|
| Baseplate | Peach Pit, Trulli Turns, Lemon Lake, Pithead Park |
| Sprocket | Condor Coast, Cranberry Corners, Strawberry Straight, Wombat Wiggle |
| Gravel | Menhir Meadow, Oast Hill, Devil's Dust, Pine Hill Leap |
| Flywheel | Gaucho Gallop, Kiwi Climb, Cobnut Copse, Snowshoe Sweep |
| Legends | Royal Run, Dry Lagoon, Sakura Swirl, Rouge Ridge |
| Corkscrew | Serpent Summit, Lakeshore Plunge, Red Rocket, Twister Pines |
| Axle | Delta Dash, Bucketwheel Bend, Foundry Flats, Amber Arc |
| Chicane | Turret Twirl, Capybara Curves, Smokestack Swerve, Dumpling Dodge |
| Turbo | Egg Tart Esses, Headframe Hustle, Mango Moonshot, Oryx Oasis |
| Hangar | Neon Nights, Hairpin Hall, Bohemian Bends, Spark Deck |
| Keystone | Windmill Ridge, Launchpad Loop, Magma Mile, Castle Keep |
| Gearbox | Timberline, Frostbite Forest, Dune Drift, Whistlestop Woods |
| Farm | Haybale Hustle, Muddy Meadow, Cornfield Curl, Barnyard Bounce |
| Polar | Penguin Parade, Glacier Glide, Frozen Fjord, Aurora Avenue |
| Harbour | Tugboat Turns, Container Corridor, Drawbridge Dash, Breakwater Blast |
| Fairground | Candyfloss Corners, Waltzer Whirl, Helter Skelter, Rollercoaster Rush |
| Volcano | Ember Esses, Basalt Bluffs, Caldera Corkscrew, Pumice Plunge |
| Canyon | Cactus Canyon, Rattlesnake Ridge, Mirage Mesa, Gold Rush Gulch |
| City | Lantern Lane, Skyline Sprint, Double Decker Dash, Tuk Tuk Turns |
| Alpine | Cowbell Meadow, Gondola Gorge, Slalom Slopes, Summit Switchback |
| Island | Windsurf Way, Coral Cove, Blue Lagoon, Penguin Point |
| Jungle | Parrot Perch, Cascade Creek, Pyramid Plunge, Monsoon Mire |
| Sky | Cumulus Curl, Weathervane Way, Zeppelin Zigzag, Skylark Swoop |
| Moon | Dome Dash, Crater Cruise, Lunar Leap, Rocket Rim |

The Legends Cup shrinks famous race tracks to kart size. Gravel mixes asphalt and gravel. Hangar is indoor, and one track has an upper deck. Corkscrew has drops and upside-down bends. Sprocket has a crest and a jump on its long straights. Flywheel goes up and down real hillsides, one of them in the snow. Chicane has tight bends one after another, with banked hairpins on one course. Turbo is the longest and twistiest, with a jump on a long straight and a loop in the mine. Farm is made up, the easiest cup, with mud and a ford, blind bends in the corn and a drive through barn. Alpine has open switchbacks, ice and a ski jump. Harbour is made up too, with walls between the container stacks, a drawbridge jump and a breakwater with the sea on both sides. Canyon has a drop each side of the road, and a train crosses it. Jungle has mud on the road. Polar is made up, with ice to slide on, a jump over a crevasse and open edges on the frozen fjord, and Aurora Avenue is raced at night under the northern lights. City is raced at night. Fairground is made up too, with the rides spinning round the road, Candyfloss Corners at dusk and Rollercoaster Rush at night on coaster track with a loop and a corkscrew. Volcano is made up, with lava to burn in, ash beside the road, open edges up on the crater rim, a jump you can miss over the lava on Pumice Plunge, and Caldera Corkscrew raced at night by the glow of the lava. Sky has nothing under the road edges, with big jumps and two loops on one course. Moon is made up, with low gravity so the jumps go a long way, craters beside the road, a glass tube to drive through on Dome Dash and a rocket on its launch gantry on Rocket Rim.

Walls keep you from falling off, and tire stacks stop you cutting between nearby bits of road. Curbs can bounce your wheels into the air. Trees, fences and billboards break apart when you hit them, and crashes knock holes in buildings and grandstands. The loose bricks stay until the race ends. Tire stacks lose their top tires but keep the bottom ones.

### Track editor

Tap pieces onto the end of the road. There are straights, bends, S bends, humps, ramps, jumps, loops, wall rides, banked bends and shortcuts. Tap a piece to remove it, add pieces after it, change its surface or add and remove walls.

The drawer has 114 parts under Straights, Bends, Offsets, Hills, Banked and Specials, with Landmarks in its own tab. Straights run from 8 to 128 m and follow the direction of the road. Bends has 15°, 30°, 45°, 60°, 75° and 90° parts, each from tight to extra wide, with left and right beside each other. Offsets show how far they go along and across. Hills has 3 and 6 m ramps, 45° and 90° climbs and drops, then humps. Banked has 22° bends and 80° wall rides. Specials has jumps, crossings, loops, corkscrews and shortcuts.

Part captions show their size. Hill side views share a 6 m height scale, and loops and corkscrews show their full height in their captions. Pick a placed part to see its name and dimensions. The controller shoulder buttons change tabs and remember your last part in each one.

Pick a straight to edit its Length in metres. Offsets also have a signed Sideways distance. Type a value or use −/+ for 0.25 m steps. Everything after the piece moves with it, and Undo restores the previous dimensions.

Close it up tries to join the road back to the start using pieces from the drawer. If it can't, the layout stays as it was. Adjust the final bends or straights and try again. The card in the corner says what's stopping the course being raced. Pick the ground, colours, trees and hills, then place landmarks like windmills, castles and lighthouses. The Moon base, Lunar ridge and Crater rim themes have the Moon's low gravity, so jumps go further. On the Island themes, paint grass, sand, mud, gravel or ash out in the sea to make islands away from the road.

Join ends previews one smooth connector between ground-level ends on flat ground. Use join adds it, or Cancel leaves the layout as it was. Ends that need a turn tighter than the road can carry need more room first.

On the **Paint** tab, pick **Eraser** and tap a lake or river to remove the whole thing. To remove a river under a lake, pick **River** and tap where the river runs.

Saving puts the start line on the longest straight. Your course then appears in the race lists with its own records.

Set Map rotation on the course card to turn its icon and race map in 15° steps. The road and landmarks stay in place.

Ground-level road can touch or cross itself for figure eights. Leave the walls off at the crossing. Raised road still needs enough clearance above the road underneath.

### Sharing designs

Share a driver, kart, course or whole cup as a code or a file. A course code is about 400 characters, so you can paste it into a message. On a phone you can send either through the share sheet. On a computer you copy the code or save the file, and in a browser you download it.

Courses with angled bends or 16 m straights need an updated game to import. Everyone in an online race needs the updated game. Existing saved designs still work.

Open Creations from the main menu to edit, rename, duplicate, share or delete your saved courses, cups, karts and drivers, including imports and unfinished designs. Use the play button beside a course to test drive it, then return to the course list. Duplicate suggests a free name you can change before saving the copy. Import accepts a code or file and opens its tab. Deleting a saved design leaves editor drafts and the courses copied into cups alone. Renaming a course or cup changes which records are shown for it.

Use **Sort** to change the order of your designs. In **Creations** › **Browse online**, you can sort shared designs by upload date, last update, uploader or name and reverse the order.

The gallery shows which designs you've downloaded and which have updates. Use **Download all** to get missing designs and updates from the filtered list or an open pack. Updates save a new copy so you keep your edits. After adding a course, choose **Test drive** to try it and come back to the gallery.

In the driver screen or garage, use Share in the file menu. To import one, open Load and choose Add a driver or Add a kart, then paste a code or open a file. Courses and cups have Add buttons on their pages. Share a cup from Your cups or while changing it. Cups include their custom courses in race order, and copies aren't added twice. Online the host sends the course or cup to everyone. Keep in the lobby saves it to yours.

## Weather and time of day

Pick the weather and time beside the difficulty, or leave them to chance. A course can have its own set in the editor.

Reverse and Mirrored are toggles beside weather and time. Each is independent, the whole cup uses them, and time trial records are kept separately. Jumps still have a kicker.

- Morning, day, evening, dusk and night change the sun, sky and shadows. At night the moon casts fainter shadows.
- Rain makes the road shiny and slippery. Puddles slow you and grip less again. Puddles and drifts grow over the race, and the AI goes round big ones when there's room.
- Snow covers the ground and scenery. The cleared road is wet and slippery, and drifts blow across it from the windward side. The deeper a drift, the more it slows you.
- Fog hides the distance, storms bring heavy rain and lightning, and dust storms cover sandy courses.
- Course lamps and kart lights come on when it's dark. Headlights light the road and tail lights brighten when you brake.

Course weather and Course time use the settings saved with the course. If the course leaves them open, the weather suits the climate and time trials use clear weather and daytime for any open setting. Pick Random weather or Random time to give every option an equal chance each race, or pick a specific condition. Indoor courses stay the same, and cities and courses with Always this time keep their fixed time.

Outdoor records count in clear weather during the day or at the course's fixed time. Indoor runs always count. Other conditions still show your times. The AI adjusts its driving, and everyone online gets the same weather and puddles.

## Controls

Touch, controllers and keys work in the menus, races, garage, driver screen and track editor. Each player picks a controller and changes their keys and buttons in Settings. Tap a binding, then press its replacement.

On a phone or tablet the touch controls are capped by the screen's physical size. Pick Small, Medium or Large and slide the controls up or down in Settings or the race menu.

Menus open on their first item, and go back to the last one you picked. Power-ups start on LB and RB, and on L4 and R4 on a Steam Deck. Pick the Xbox or Switch button layout in Settings. On a computer the controller rumbles with hits, landings and slides, and Controller rumble in Settings turns it off. A Switch controller uses the names printed on its buttons. Press A on a name box to open the screen keyboard, X to delete, Y for a space and Start to finish.

## Online

Up to eight karts can race together, with AI in the empty places if the host wants them. The host picks a race or cup. Two players sharing one phone can join together.

- On the same Wi-Fi, host on one phone and its game appears on the others.
- For a hotspot, turn it on, join it with the other phones and host on that phone.
- For Wi-Fi Direct, host over Wi-Fi Direct and use Find Wi-Fi Direct games on the others.
- For Bluetooth, pair two or three phones, then host and join over Bluetooth.
- A dedicated server runs races on your network or the internet, with an admin page. Phones and browsers can join it. See [server/README.md](server/README.md).

Everyone has to be on the same version of SnapRacers to play online.

In a browser you can join a server but not host or find games. Web players need the server to have a certificate.

## Graphics and sound

Under **Settings** › **Display**, turn on **Reduce storm flashes** to stop lightning from lighting up the course. You can also change the graphics here. Medium and Low draw at a lower resolution and keep the menus sharp. They reduce shadows, distant scenery, crowds, rain and snow. On phones and tablets, High also draws at a slightly lower resolution and leaves out edge smoothing and sky reflections, and Ultra has the full effects. Low draws headlight beams only for your kart, Medium for nearby karts and High for karts up to 40 metres away. Things you can drive into stay in place at every setting.

The menus play the menu tune once, then shuffle through the 24 race tunes, fading between them and playing each one before any repeat. A race plays its cup's tune first, then shuffles the same way. Moving between menus and editors keeps the current tune playing. The music was made in Acidulous.

Each engine has its own sound. Tires squeal, surfaces rumble, bricks clatter and the wind gets louder as you speed up. Drifts have their own tire sound on asphalt, dirt and snow, and a whoosh when the turbo kicks in. Under **Settings** › **Sound**, use **Race cues** for the countdown, lap, finish and podium sounds. The homing brick warning is under **Power-ups**.

## Building

SnapRacers uses Godot 4.7.2, the Compatibility renderer and Jolt physics. The scripts expect these local tools, which aren't in the repo:

- `tools/godot/Godot_v4.7.2-stable_linux.x86_64`, with an empty `._sc_` file beside it to keep settings in `tools/godot/editor_data`
- Godot 4.7.2 export templates in `tools/godot/editor_data/export_templates/4.7.2.stable`
- Android SDK and Java 21, set under Export › Android in the editor settings

```sh
tools/build-engine.sh             # Android engines, arm64 and x86_64
tools/build-engine.sh --release   # with full optimisation for a release
tools/build-engine.sh arm32       # engine for older 32-bit phones
tools/build-android.sh            # phone APK, arm64
tools/build-android.sh --arm32    # phone APK, 32-bit
tools/build-android.sh --install  # x86_64 APK, installed on SnapRacers_Pixel_5
tools/build-engine.sh web         # browser engine
tools/build-web.sh                # browser build in build/web
tools/build-web.sh --serve        # serve over HTTPS on port 8060
tools/build-engine.sh desktop     # Linux x86_64, Linux arm64 and Windows engines, in Docker
tools/package-desktop.sh          # .deb, AppImage, setup.exe and zip in build/desktop/release
tools/build-release.sh            # everything, in ~/Projects/releases/snapracers-V
tools/build-plugin.sh             # Android network plugin
tools/build-server.sh --run       # build and run a local dedicated server
```

The custom engine includes only what the game uses, listed in `tools/engine/profile.py`. Building it needs the Android NDK and `uv` for scons. The build script applies the patches in `tools/engine` for shader and script loading. Rebuild the engine when Godot, the profile or the patches change. The Android build uses the stock engine if the custom one isn't there.

The browser engine needs [Emscripten](https://emscripten.org) in `~/.local/share/emsdk` or at `EMSDK`. It runs without threads and can be served as static files.

The Android network plugin is Kotlin code in `android-plugin` for NSD, Wi-Fi Direct and Bluetooth. The Android build rebuilds it when needed, using Gradle from Godot's Android template. `addons/snapracers_net` adds it to the APK.

Phone builds use my release key from `../Keys` when it's available, otherwise the Android debug key. Build output and the engine compile cache go in `build/`.

The game code is in `scripts`, and parts, karts, drivers and courses are JSON in `data`. [tools/parts](tools/parts/README.md), [tools/characters](tools/characters/README.md) and [tools/sound](tools/sound/README.md) make the models and sounds. [tools/stock-karts](tools/stock-karts/README.md) builds and compares stock vehicles, and [tools/track-design](tools/track-design/README.md) turns real circuits into track pieces.

### Menu pictures

Run these scenes in Godot with a display. The paths are relative to `tools/shots/`.

| Scene | When to run it |
|---|---|
| `boot.tscn` | After changing the splash layout or logo. Keep the import setting for `art/ui/boot.png` on **Skip**. |
| `cup_outlines.tscn` | After changing a stock course, a cup colour or how outlines are drawn. Reimport `art/ui/cup_outlines.png` afterwards. |
| `menu_candidates.tscn` | To take three photos per course to choose from. Pass an absolute output folder after `--`, then the course IDs. Without IDs it skips the Baseplate Cup and takes the rest. |

## Testing

To time startup and a race with a fresh profile on Linux, run this with a display. The last two numbers are seconds of racing and the seed. Use a new data folder for each cold start.

```sh
XDG_DATA_HOME="$PWD/build/launch-profile" tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path . res://tools/perf/launch_perf.tscn -- peach_pit rain day 180 12345
```

Add `menu` after the seed to stop at the menu or `effects` to try shockwaves and ghosts during the race.

Run the headless tests on the computer:

```sh
tools/run-tests.sh
```

They check driving, building, damage, power-ups, weather, cameras, menus, controllers, sharing, courses and race modes. They also drive every stock vehicle around a lap and race two copies of the game over the network. Network and dedicated-server races run in real time, so the suite takes a while.

To check AI steering and overtaking, or race eight AI karts around all 96 courses:

```sh
tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --fixed-fps 60 --path . -s tests/ai_drive_test.gd
tools/soak/soak.sh
```

The soak writes logs for each course and `summary.txt` in `build/soak`. You can give it course names to run only those courses, for example `tools/soak/soak.sh peach_pit launchpad_loop`.

The dedicated-server test works on its own server or a running one with `tools/run-server-test.sh --running`. See [server/README.md](server/README.md) for Docker and server setup.

## Licence

SnapRacers is free software under the GNU General Public License, version 3 or later. See [LICENSE](LICENSE).

Copyright © 2026 Dan Hunke.

It uses the [Godot Engine](https://godotengine.org), under the MIT licence. Courses are traced from OpenStreetMap map data, © OpenStreetMap contributors, under the Open Database Licence. The ground around the courses comes from the Copernicus GLO-30 height map, © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.
