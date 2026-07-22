import Foundation

enum PersonalInventorySeed {
    static let categories: [String] = parsed.map(\.category)

    static let items: [InventoryItem] = parsed.flatMap { section in
        section.items.map { InventoryItem(text: $0, category: section.category, timestamp: seedDate) }
    }

    private static let seedDate = Date(timeIntervalSince1970: 1_783_468_800)

    private static let parsed: [(category: String, items: [String])] = rawInventory
        .split(separator: "\n", omittingEmptySubsequences: false)
        .reduce(into: [(category: String, items: [String])]()) { result, line in
            let text = String(line)
            if text.hasPrefix("# ") {
                result.append((String(text.dropFirst(2)), []))
            } else if text.hasPrefix("- "), !result.isEmpty {
                result[result.count - 1].items.append(String(text.dropFirst(2)))
            }
        }

    private static let rawInventory = """
# Cameras & Photography
- Instax mini 12
- Instax mini 7
- Instax film (2)
- polaroid pic holder
- Shutterfly pics
- SONY cam bag
- Canon SL2
- GoPro White
- GoPro Case
- reload able film cam
- big cam bag
- big go pro cam bag
- Sony nex 5
- tripod (2)
# Computers, Tablets & Desktop Tech
- Intel 13inch macbook pro
- Ipad (3)
- imac
- homepod mini
- logi keyboard
- logi mouse
- magic mouse
- Apple pencil
- Laptop holder
- Ipad holder
- Ipad screen protector
- Screen protectors iphone (2)
- aukey desk light
- book light
- Xbox controller
# Phones & Mobile Accessories
- alcatel 5004R AT&T phone
- Samsung phone
- SIM card pin
- tablet holder for car
- Iclicker
# Smart Home & Entertainment
- Wyze Cam v2
- Projector
- Nintendo Switch
- nintendo switch case
- JBL Pulse 4 speaker
- Amazon echo
# Storage Media & USB Hubs
- SD card case
- 32GB sd card (4)
- 2 GB sd card
- 64 GB sd card
- 32 GB USB drive
- 124 GB USB/USB-C drive
- 64 GB USB/USB-C drive
- 64 GB USB drive
- USB-C mini hub
- USB-C big hub (mac)
- 4 USB port hub
# Charging, Power Strips & Batteries
- wireless charger
- portable charger
- pink charging station
- EU Apple AC adapter
- Apple 12W USB Power adapter (4)
- Apple 5W USB power adapter (6)
- Wyze AC/DC adapter
- Alcatel 5V USB power adapter
- Insignia 20V USB-C power adapter
- Apple 20W USB-C power adapters (2)
- Apple 30W USB-C power adapter
- Apple 96W USB-C power adapter (2)
- 4 in 1 15W charging stand
- UK Apple AC adapter (2)
- EU to AU travel adapter
- UK to US travel adapter
- Long 3 prong to 3 prong extension cord
- Long 2 prong to 3 2prong outlets extension cord (2)
- extra long GE surge protector power strip 6 outlets 3 prong
- Amazon smart plug 3 prong
- small 3 prong to 3 outlet 3 prong extension cord
- Long 3 prong to 5 3prong outlets power strip
- Wall tap 3 3 prong outlet surge protector
- Wall tap to 2 prong outlet surge protector
- 6ft Apple AC Power adapter extension cable (2)
- 9V battery (2)
- AA battery (8)
- AAA battery (2)
# Cables & Connectors
- USB to USB-C
- USB to USB-C (9)
- USB to micro USB (7)
- USB to mini USB (3)
- USB-C to USB-C (10)
- USB to DC 3.5 * 1.1
- USB-C to apple watch (2)
- USB-C to lightning (6)
- lightning to jack cord
- lightning to jack adapter
- Jack to double jack adapter
- USB to lightning (1)
- USB-C to micro USB (1)
- Long USB to USB adapter
- USB to apple watch (1)
- USB-C to mini USB
- Wired headphones jack
- headphone jack extender
# Headphones & Personal Audio
- airpod max
- broken airpod max
- Sony XM5
- Turtle beach headset
- Beats Solo pro
- audio technica headset
- Airpod replacement ear tips (4)
- airpod max extra ear muffs
- Airline headphones (2)
# Microphones & Recording Gear
- audio tecnica mic
- mic stand
- desk mic holder
- extra audio technica mic holder
- Pyle mic
- Floor mic stand
- audio tecnica pop filter
- mic pop filter
- XLR mic cord
- make music USB mic
- XLR mic to jack
- Audio technica audio interface
- Scarlett focusrite
- blue mic line
# Music Production & Keyboards
- iRIG keys pro keyboard
- roli seaboard blocks
- iRIG ipad cord
- iRIG USB cord
# Guitars
- Fender sonoran mini
- Fender dreadnought
- Fender Tele
- Martin mini guitar
- acoustic guitar electric addition
- Guitar hardcase (2)
# Amps & Amp Accessories
- Fender mustang amp
- 5R amp
- mini amp
- fender foot pedal
- Fender key holder
# Guitar Accessories
- fender tuner
- Guitar pick punch
- Guitar jack doubler
- Guitar string pins (acoustic guitar)
- Fender acoustic strings
- Ernie ball slinky 2226 strings
- Martin acoustic strings MA150
- Guitar peg turner
- Guitar peg drill but
- misc guitar picks
- Jane wendy guitar picks
- fender tokyo guitar picks
- Capo (3)
- D'addario guitar picks
- guitar truss rod tool
- black guitar jack
- orange/yellow long guitar jack line
- blue guitar jack line
- Guitar wall mounts (4)
- Woodstock guitar pick tin
- pick geek guitar tin (3)
- harmonica
# Drums & Percussion
- alesis nitro drum kit
- Alesis DM7X console
- Alesis DM7X snare pad
- drum seat
- Extra alesis drum pad
- drum stick holder
- drum sticks (7)
- Talking drum + stick
- drum key
- Syncopation drum book
- Jazz drum book
- drum notebook
# Other Instruments
- flute
# Eyewear & Sunglasses
- chanel sunglasses (light pink/tan)
- miu miu sunglasses (black)
- D&G prescription glasses
- SUNSKI sunglasses (brown)
- dunkin sunglasses (pink)
- UO sunglasses (pink)
- prescription coach sunglasses (black)
- Pit Viper sunglasses
- codman sunglasses
- ray ban prescription glasses
# Notebooks, Planners & Journals
- Cardboard journal
- DWK red journal
- 2026 planner
- griptape cardboard notebook
- black journal
- stave book
# Stationery, Arts & Writing Supplies
- ink pen + ink (6)
- pencil case
- erasers (9)
- sharpener (2)
- misc crayons
- mini paint sets (6)
- Mesh drawing supply bag
- turtle metal bookmark
- misc stationary
- misc sharpies
- Post it notes (6)
- Post it notes
- Flashcards
- White out (2)
- paper cup/paper holders
- mini dictionary
- mini sharpie
# Office Tools, Adhesives & Fasteners
- Stapler
- Calculator (2)
- graphing Calculator (2)
- hole puncher
- 3 hole puncher
- Superglue
- Label machine
- Sticker case
- Double sided wall squares
- Handwritten labels
- Blue wall tack
- masking tape
- Velcro comm and strip
- gorilla tape
- painters tape
- double sided tape
- grey ruler
- Sewing ruler
- adhesive wall hangers
# Crafting, Sewing & Adhesives
- Sewing thread
- Sewing needles
# Luggage & Suitcases
- Big suitcase
- Purdue Gold medium suitcase
- Louis Vuitton carry on
- luggage scale
- Packing cubes (6)
- airtag holders (3)
- Delta gold bag tag (2)
# Backpacks & Duffel Bags
- Yellow Kipling backpack
- Purple cotopaxi 8L backpack
- Orange Cotopaxi Lagos 25L backpack
- Blue UA SSA Golf 31 L backpack
- Purple salomon 12L backpack
- Purple Reebok 25L duffel bag
- Green Patagonia 55L black hole duffel bag
# Designer Bags & Pouches
- Louis Vuitton purse
- Dior pouch
- LV pouch
- BA toiletry pouch
- Louis Vuitton tote bag
- Portfolio bags
- Clear waist bag
# Lanyards
- Cary lanyard
- L&C lanyard
- Shady side lanyard
# Airline Amenity & Flight Bags
- Qatar (2) travel bag
- Delta PE (6) travel bag
- Lufthansa (2) travel bag
- United PE (2) travel bag
- United B (1) travel bag
- Delta B (4) travel bag
- Air France B (3) travel bag
- Virgin atlantic PE (1) travel bag
- Air France PE (3) travel bag
# Canvas Totes & Drawstring Bags
- Arhaus tote bag
- Vineyard vines tote bag
- adidas fannypack
- vans duffle bag
- London tote
- Moe hook store tote
- macka tote
- regatta wear tote
- bónus grocery bag
- BSA drawstring (2)
- Uber one tote
- urban outfitters tote (2)
- Lululemon tote
- Santorini tote
- footlocker tote
- hungrypanda tote
- hilton laundry bag
- purdue laundry bag
- oadie bag
- adidas shoebag
- LV shoe bag (4)
- Supreme bag (2)
- Greece drawstring
- Purdue crew drawstring
# Grocery Bags
- bónus grocery bag
- Large IKEA grocery bag (2)
- Buc-ees freezer grocery bag
- TJ Indiana grocery bag
- TJ Oregon grocery bag
- TJ minnesota grocery bag
- TJ san fransisco grocery bag
- TJ Freezer grocery bag
- TJ Wisconsin grocery bag
- LIDL sack grocery bag
- San fransisco grocery bag
- Large Target grocery bag
- Medium Target grocery bag
- Green France grocery bag
- TJ Chicago grocery bag
- Potato sack tote from France
# Hats & Beanies
- White adidas fishing hat
- NBA all star weekend hat
- Spitfire bucket hat black
- Purple nike hat
- tan US Alcatraz hat
- Blue US Rowing hat
- White United wear out hat
- Blue Nike SB hat
- white SSA hat
- Black toy machine hat
- Nike SB safari bucket hat
- Fender tokyo cap
- Iceland puffin beanie
- Arcteryx beanie
- Spitfire beanie
- bean beanie
- Statue of liberty hat
# Socks
- Nike SB socks (3)
- Tye dye Nike socks (2)
- medium white adidas socks (3)
- long white adidas socks (3)
- medium coloured/white adidas socks (4)
- crew white adidas socks (2)... (*laundry... ytbd on 3)
- long thick adidas socks (3)
- pink medium adidas socks
- crew black adidas socks (4)
- long pastel adidas socks
- grey champion ankle socks (2)
- ACG blue/orange long socks
- black new balance hidden socks
- Blue SSA socks
- Blue ankle socks
- Delta ankle socks
- lacoste ankle socks
- CK white ankle socks
- misc pink ankle socks (3)
- white onitsuka tiger socks (2)
- grey onitsuka tiger long socks
- crew black converse socks (3)
- crew white converse socks (3)
- Toy machine socks
- grey striped toy machine socks
- Toy machine "bury the hatchet" socks
- christmas socks (3)
- Red christmas long socks
- hand kerchief socks (2)
- girl socks
- long white vans socks
- Pink thrasher socks
- misc white crew socks (2)
- purple crew socks grape
- pink crew socks strawberry
- Kapital thick multi colour socks
- fluffy white socks
- fluffy blue/white socks
- fluffy blue socks
- fluffy long blue bear socks
# Underwear
# Sleepwear
# Shirts & Tops
# Jackets & Outerwear
# Bottoms (Pants, Skirts & Shorts)
# Dresses
# Athletic Shirts
# Athletic Shorts
# Belts
- Burberry belt
- Ferragamo belt orange
- Black Louis Vuitton belt
- Dickies white belt
- Red Gucci belt
- skarate belt
# Clothing Accessories & Apparel
- Army green Bandanna
- burnt orange Bandanna
- bonnaroo Bandanna
- Bomba nipple covers
# Towels & Robes
- grey towel (2)
- white towel (2)
- brown towel (2)
- beach towel (2)
- Face towels (8)
- Japan Robe
# Cold Weather Wear
- Acne studios scarf
- North face head cover
# Twin Bedding & Linens
- purple sheers set
- white sheers set
- green sheers set
- twin duvet
- twin duvet cover
- twin XL blue sheets
- twin XL tan sheets
- twin XL white sheets
# Full & Queen Bedding
- Purple full duvet cover
- white green full duvet cover
- green floral duvet cover
# Pillowcases
- floral green pillowcase (2)
- purple pillowcase (4)
- green/white pillowcase (2)
- white pillowcase (2)
- floral white pillowcase (2)
- long white pillowcase (4)
- green pillowcase (2)
- blue king size pillowcases
- white pillowcase
# Sneakers & Athletic Shoes
- Purple Air Jordan 1
- Pink Air Jordan 1
- pink air jordan 1 low
- Air Jordan 4 white/red
- Nike Blazer mid 77
- AF1
- Nike trail runners
- New balance 574
- Nike free run
- Brooks running shoes
- Asics Tennis shoes
- Salomon trail runners
# Streetwear & Casual Shoes
- Pink onitsuka tiger
- White onitsuka tiger
- Yellow onitsuka tiger
- Brown Onitsuka tiger
- cow print Adidas Samba
- White/Pink adidas samba
- Black adidas Samba
- Sean Weatherspoon Adidas gazelle
- Red puma speedcats
- Black converse
- Pink converse
- Converse chuck 70 high
- Louis Vuitton shoes
- Steve Madden heels
# Sandals & Slip-Ons
- Purple/pink birkenstock
- Brown Birkenstock
- White Birkenstock
- Shrek crocs
- Blue crocs
- Grateful dead Sanuk S
# Outdoor & Skate Shoes
- Nike SB dunk sweet water
- Merrell Wrapt Mid hiking boots
- Vans hiking boots
- Nyjah skate shoes (Nike)
- Brighton Zeuner Vans
- Baker vans slipon
# Shoelaces & Shoe Care
- Vans cushion insoles
- Red Vans shoelaces
- Brown merrell shoelaces
- Red Nike SB shoelaces
- Pink + White adidas shoelaces
- Night purple Nike shoelace
- Black vans shoelaces
- White Nike SB shoelaces
- Suede shoe cleaner
- 10 level shoe rack
- 3 level shoe rack
# Skateboarding Hardware & Tools
- skate trucks (2)
- Grip cleaner
- Skate wax (2)
- Skate stoppers
- black diamond griptape cutters
- wheels (5)
- Scrap griptape
- Silver skate tool
- Brown/teal skate tool
- Skateboard
- Pennyboard
- Skate helmet
- Extra skate decks (4)
# Fitness, Massage & Recovery
- foam roller
- quad roller
- firm rolling ball
- 2.5 lb weight (2)
- small resistance band
- medium resistance band
- long resistance band
- foot massager
- massage gun
# Tennis
- tennis racket damp (3)
- tennis racket overgrips (12)
- Babolat Pure Strike tennis racket
- Babolat Rafa Pure Aero tennis racket
# Golf
- Wilson golf bag + clubs
# Misc Sports
- Swimming goggles
- life vest
# Camping & Wilderness Gear
- Gregory Deva 60L
- big Agnes sleeping bag
- Montbell headlamp
- Hydrapak 2L water bladder
- Thermarest Z lite foam pad
- Sleeping 2in inflatable pad
- iClimb camping chair
- Airline blanket (goes in camping)
- small airline pillow (goes in camping)
# Tools, Utility Blades & Hardware
- 20V drill
- 4V drill
- drill bit set
- Hammer
- screws & anchors
- Misc hex allen keys
- Misc furniture hardware
- Wescott box cutter
- Black wescott scissors
- Sharpening stone
# Small Plastic & Desktop Storage Trays
- small storage tray (7)
- Long storage tray (6)
- wide storage tray (5)
- Can storage tray (4)
- Small clear tray
- medium clear tray (2)
- brown table storage basket (3)
- Hooked Ikea bin for cabinet
# Large Totes, Hard Cases & Shelving
- white storage bin
- 9inch storage tray (2)
- 6qt storage container (6)
- 11 in x 11 in storage cube basket (6)
- 20 gallon heavy duty storage bag (2)
- 60 gallon heavy duty storage bag (2)
- Grey storage box (2)
- 3x3 cube shelf
- hook shelves 2ft (3)
- White wired basket (2)
- over door hook (2)
- Small kitchen rolling cart
- Step ladder
- black IKEA stool
- IKEA shelf unit (in bathroom)
- rolling cart (ok if already added)
- Grey storage bag
- Adjustable wall mount (2)
# Laundry & Garment Care
- ironing board
- iron
- steamer
- big lint roller
- small lint roller
- fabric lint shaver
- Dryer sheets
- White laundry basket
- Rolling Laundry cart
- Black mesh foldable laundry bag
# Floor Care & Vacuums
- Broom
- dyson ball animal vacuum
- Vacuum accessories
- Swiffer power mop
- Swiffer Sweeper (2)
- Swiffer duster (2)
- Swiffer wet cloths
- Swiffer power mop replacement pads
- Swiffer dry pads (5 packs)
# Cleaning Sprays, Brushes & Bathroom Utility
- Oshang toilet cleaner
- Silver room trash can 8 gal
- White waste bin
- red waste bin
- 32 Fl oz spray bottle
- scrub brush (2)
- scrub mommy
- Clorox extendable scrubber
- Windex
- Oxi clean white revive
- Oxi clean max force
- Tide antibacterial fabric spray
- box of cleaner
- Clorox replacement brush
- Air Wick wall plug (4)
- Glade refill (3)
- Glade wall plug
- poop spray
- Rolling shopping cart
- levoit air purifier
- extra air purifier filter
- Rug adhesive
- Carpet tape
- antibacterial wipes (3)
# Home, Holiday & Ambient Decor
- wall lights (3)
- christmas trees (2)
- tree lights
- painted nutcrackers (2)
- Small candles (4)
- mushroom match holder
- decorative candle holder
- long candle
- Colourful coat rack with 4 pegs
# Kitchenware
- Red solo cups pack
- Dixie paper bowls pack
- 32 oz gatorade bottle
- 28 oz gatorade bottle
# Medical, First Aid & Personal Safety
- tide to go (6)
- band aids
- Hand sanitizer
- 2 fl oz hand sanitizer
- narcan (2)
- Covid tests
- puke bag
- instant hot pack (2)
- face masks (2)
- Alcohol prep pads pack
- 91% Isopropyl alcohol expires 2028
- hydrogen peroxide topical
- Acetaminophen expires May 2026
- Vicks vaporub
- cetirizine allergy relief (2) expires June 2026 and September 2027
- Neosporin expires December 2027
- Dramamine expires July 2027
- Thermometer
- TUMS expires February 2027
- Hyland PRID
- eyeglass wipes (4)
# Oral Care
- toothbrush holder
- Smiledirect water flosser
- aquasonic toothbrush case
- Dental care kit
- Tongue scraper
- Smile direct charger
# Hair Styling, Brushes & Accessories
- Yellow headband (for washing face)
- Hairbrush
- Pony tail holders
- Bristle brush (2)
- TYMO hair brush straightener
- Afro hair pick comb (3)
- pocket comb (6)
- parting/cutting comb
- double sided edge comb brush
- Hair clip (7)
- Teasing brush
- Blow dryer
- Flatiron
- Claw clip (9)
- Rat tail styling comb
- 6 oz squeeze bottle
- Hair band (for washing face) (3)
- Durag
- rollers from Ireland
# Bathroom Storage & Hooks
- Suction cup corner basket
- IKEA triple hook suction cup
# Bath, Shaving, Mirrors & Cosmetics
- Hair treatment cream
- Dry shampoo
- hair mousse
- Olive oil hair moisturizer
- Thermal heat protectant spray
- pocket tissues (4)
- Soap bar tray
- Shaving cream (5)
- mini loofah
- shower gel (6)
- Bar of soap (4)
- Bathing sponge (5)
- Starface mirror case
- Santorini hand mirror
- Flamingo 5 blade razor refill (4)
- labena clay face mask
- United toiletry bag
- Pimple needle kit
- Acuvue contact lenses expires December 2028
- Diptyque contact case
- Contact lens holder
- Shower cap (3)
- tweezers pack
- Eyebrow brush
- Derma planer
- eyelash curler
- Vanity mirror
- Tampax S Box
- Tampax R Box
- 50ml MONDAY conditioner
- Diva cup
- Foot Scraper
# Guest Toiletries
- mini square toothbrushes
- disposable tongue scrape
- Qatar toothbrush (7)
- Misc toothbrush (7)
- 5ml toothpaste (4)
- 20ml mini mouthwash (4)
- Hotel brush/comb
- Qatar shaving stick (4)
- hotel shower cap
- 20ml diptyque conditioner (6)
- 20ml diptyque lotion (4)
# Sunscreen & Deodorant
- Cerave sunscreen stick expires July 2026
- lip balm (3)
- 0.35 oz native deodorant
- Purdue sunscreen lotion (2)
- Christian dior hand lotion 1.7 fl oz
- Aquaphor .35 fl oz lip repair (1)
- Cactus lip balm
- Sunscreen lip balm
# Designer Fragrances & Cosmetics
- MFK amyris 1.2 fl oz perfume
- Miss dior 3.4 fl oz perfume
- MFK 5ml perfumes (6)
- Elf lip oil
- misc 2ml perfumes (9)
- Diptyque 10ml lotion (2)
- Christian Dior rouge lipstick
# Nail Care & Nail Stuff
# Fine Jewelry & Keepsakes
- rowing medals (3)
- bonnaroo bracelets (2)
- Misc Vacation keychains
- HHS grad tassel
- foreign currency
- Gucci earrings
- Diamond necklace
- multi colour pastel necklace
- 2 ring necklace
- sphere necklace
- Blue white (U) earrings
- Brown teardrop earrings
- Ball stud earrings
- ankara bangles
# Pins & Badges
- HHS alumni pin
- Paris 2024 golf pin
- IMPALA skateboarding pin
- Feed pin
- Purdue pins (2)
# Lighters & Fire Starters
- ZIPPO lighter extra case
- Supreme ZIPPO lighter
- Zippo lighter fluid
# Plushies, Board Games & Novelties
- Squishmallow (2)
- Longhorn teddy bear
- TY Beanie baby trinket
- Slinky panda
- Box of legos
- Whoopi cushion
- We're not really strangers
- kinder egg toys in egg (4)
- nintendo plushy
- Football costume
- 2016 bday gift
- kinder toys
- Disney wizard ears
- Disney telescope
- Collapsible shot glass
- Nerf gun
# Small Trinkets & Desk Decor
- Kirby long legs trinket
- Cool duck trinket
- Boogie boards trinket
- Costume jewelry trinket
- Paddington bear trinket
- tech deck trinket
- shark trinket
- hand trinket
- Egypt desk statue
- Globe desk statue
- KLM desk statue
- Axolotl desk statue
- Cowboy boot desk statue
- Pompei desk statue
- Head from dad desk statue
- IKEA hand desk statue
- Iceland puffin desk statue
- nigeria canoe desk statue
- nigeria ornament mask desk statue
- Coin bank
# LEGO Model Sets
- Red race car LEGO
- James bond car LEGO
- White car LEGO
- Monster truck LEGO
- Batman car LEGO
- Fender guitar LEGO
- Fender amp LEGO
- Sunflower (2) LEGO
- Plum blossom bonsai LEGO
# Wall Fine Art & Large Posters
- painting from NG (2)
- BISH USA license plate
- Cara painting
- Michael pulizzi poster
- Tyshawn jones poster
- 24/25 purdue crew poster (3)
- 23/24 purdue crew poster
- 25/26 purdue crew poster
# Personal Records, IDs & Credentials
- Purdue diploma
- Shady Side diploma
- plane tickets
- Social security card
- birth certificates
- Purdue crew business card
# Household Sundries & Paper Goods
- york straw
- small locks (4)
- Umbrella
- insect repellent 2.5 oz
- baggie of cotton balls
- measuring tape
"""
}
