package mods.inventory_merchant;

import account.ItemInfo;
import brain.stateMachine.State;
import brain.uI.UIButton;
import gameMasterDictionary.GMInventoryBase;
import mods.api.Context;
import openfl.display.DisplayObject;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import uI.inventory.UIInventory;
import uI.inventory.UIInventoryItem;

/**
 * The money bag button on the Loot tab and the sell window it opens over the storage grid.
 * Owns only added controls; borrowed native visibility is restored on close.
 */
class Merchant {
	/** Child added to the inventory grid while the window is open, so other mods can step aside. */
	public static inline var OPEN_MARKER = "inventoryMerchantOpen";

	var ctx:Context;
	var native:Native;
	var notify:(String, Bool) -> Void;
	var inv:UIInventory;
	var root:MovieClip;
	var grid:MovieClip;
	var ui:NativeUI;
	var overlays:StorageOverlays;
	var bag:BagButton;
	var layer:Sprite;
	var marker:Sprite;
	var gridBackdrop:Sprite;
	var controls:Array<UIButton> = [];
	var cells:Array<UIInventoryItem> = [];
	var cardViews:Array<CardVisual> = [];
	var linkedStyles:Array<CardStyle> = [];
	var hidden:Array<{node:DisplayObject, visible:Bool}> = [];
	var heroDrop:MultiDropdown;
	var heroes:Array<account.AvatarInfo> = [];
	var typeDrop:MultiDropdown;
	var rarityDrop:MultiDropdown;
	var levelDrop:MultiDropdown;
	var all:Array<ItemInfo> = [];
	var shown:Array<ItemInfo> = [];
	var chosen:Array<String> = [];
	var pageLabel:TextField;
	var pageCenter = 0.;
	var pageMiddle = 0.;
	var summary:Sprite;
	var summaryArea:Rectangle;
	var windowArea:Rectangle;
	var popup:SellPopup;
	var soldPopup:SoldPopup;
	var sellProgress:SellProgress;
	var concealStage:openfl.display.Stage;
	var page = 0;
	var pendingAction:Void->Void;
	var selling:Seller;

	public var open(default, null) = false;

	public function new(ctx:Context, native:Native, notify:(String, Bool) -> Void) {
		this.ctx = ctx;
		this.native = native;
		this.notify = notify;
	}

	public function tick(state:State):Void {
		if (pendingAction != null) {
			var action = pendingAction;
			pendingAction = null;
			try
				action()
			catch (error:Dynamic) {
				ErrorLog.report("Could not finish a sell window action", error);
				notify("Inventory Merchant: " + Std.string(error), false);
			}
		}
		if (selling != null)
			selling.tick();
		if (sellProgress != null)
			sellProgress.frame();
		if (soldPopup != null) {
			soldPopup.frame();
			if (!soldPopup.isOpen())
				closeSold();
		}
		if (state == null) {
			detach();
			return;
		}
		var next:UIInventory = cast Reflect.field(state, "mUIInventory");
		if (next == null || next.root == null || next.root.stage == null)
			return;
		if (inv != next) {
			detach();
			mount(next);
		}
		if (inv == null)
			return;
		var loot = Reflect.field(inv, "mCurrentTab") == GMInventoryBase.WEAPON_CATEGORY;
		// Another full-grid editor (Ascension Helper's planner) hides the tabs: step aside while it is open.
		var tabs = NativeUI.child(grid, "tab_weapons");
		var otherEditor = !open && tabs != null && !tabs.visible;
		overlays.update(loot && !open && !otherEditor);
		if (bag != null)
			bag.visible = loot && !open && !otherEditor;
		if (!open)
			return;
		if (!loot && selling == null) {
			close();
			return;
		}
		maintain();
		linkController();
	}

	function mount(value:UIInventory):Void {
		inv = value;
		root = cast Reflect.field(inv, "mInventoryRoot");
		var asset:brain.assetRepository.SwfAsset = cast Reflect.field(inv, "mSwfAsset");
		if (root == null || asset == null) {
			inv = null;
			return;
		}
		grid = NativeUI.clipChild(root, "grid_widget");
		if (grid == null) {
			inv = null;
			return;
		}
		ui = new NativeUI(asset, native.facade());
		overlays = new StorageOverlays(ui, native, grid, inv, function() return showCardDetails());
		var tabs = tabBounds(grid);
		if (tabs != null) {
			// At the panel's top-right corner, pushed out past its right edge so the top-right card's level star stays clear.
			var side = Math.max(44., tabs.height * 0.42);
			bag = new BagButton(native.facade(), grid, new Rectangle(tabs.x + tabs.width + side * 0.1, tabs.y + tabs.height - side * 0.62, side, side),
				function() {
					pendingAction = show;
				});
		}
	}

	/** Union of the four category tabs, in the given space. */
	static function tabBounds(space:MovieClip):Rectangle {
		var grid = space;
		var result:Rectangle = null;
		for (name in ["tab_weapons", "tab_potions", "tab_pets", "tab_stuff"]) {
			var node = NativeUI.child(grid, name);
			if (node != null)
				result = result == null ? node.getBounds(space) : result.union(node.getBounds(space));
		}
		return result;
	}

	/** Levels and modifier icons on cards, unless Weapon Modifiers in Inventory Preview already draws them. */
	function showCardDetails():Bool
		return !ctx.isActive(CardVisual.WEAPON_MODIFIERS_MOD);

	// ------------------------------------------------------------------ window

	function show():Void {
		if (open || inv == null)
			return;
		var tabs = NativeUI.child(grid, "tab_weapons");
		if (tabs != null && !tabs.visible)
			return;
		open = true;
		chosen = [];
		page = 0;
		try {
			build();
			refreshList();
			maintain();
			linkController();
		} catch (error:Dynamic) {
			ErrorLog.report("Could not open the sell window", error);
			notify("Could not open the sell window: " + Std.string(error), false);
			close();
		}
	}

	function hide(node:DisplayObject):Void {
		if (node == null)
			return;
		for (v in hidden)
			if (v.node == node) {
				node.visible = false;
				return;
			}
		hidden.push({node: node, visible: node.visible});
		node.visible = false;
	}

	function add(label:String, bounds:Rectangle, callback:Void->Void, grey:Bool = false):UIButton {
		var b = ui.button(layer, label, bounds, function() {
			if (selling == null && popup == null && soldPopup == null)
				pendingAction = callback;
		}, grey);
		controls.push(b);
		return b;
	}

	function build():Void {
		layer = new Sprite();
		root.addChild(layer);
		marker = new Sprite();
		marker.name = OPEN_MARKER;
		marker.visible = false;
		grid.addChild(marker);
		var tabs:Array<DisplayObject> = [];
		for (name in ["tab_weapons", "tab_potions", "tab_pets", "tab_stuff"]) {
			var node = NativeUI.child(grid, name);
			if (node != null)
				tabs.push(node);
		}
		if (tabs.length == 0)
			throw "Native inventory tabs are unavailable";
		var top = tabs[0].getBounds(root);
		for (node in tabs)
			top = top.union(node.getBounds(root));
		for (node in tabs)
			hide(node);
		if (bag != null)
			hide(bag.root);
		// The grey category background and its dividers are separate unnamed native children.
		for (i in 0...grid.numChildren) {
			var node = grid.getChildAt(i);
			if (node == null || tabs.indexOf(node) >= 0 || node == marker || (bag != null && node == bag.root))
				continue;
			var named = false;
			for (name in ["add_storage_button", "pagination"])
				if (node == NativeUI.child(grid, name))
					named = true;
			for (index in 0...15)
				if (node == NativeUI.child(grid, "slot_" + index))
					named = true;
			if (named)
				continue;
			var b = node.getBounds(root);
			if (b.y < top.y + top.height && b.y + b.height > top.y)
				hide(node);
			// Other mods' buttons in the storage button row (Ascension Helper's ASCENSION) step aside too.
			var storage = NativeUI.child(grid, "add_storage_button");
			if (storage != null) {
				var s = storage.getBounds(root);
				if (Std.isOfType(node, MovieClip) && b.y < s.y + s.height && b.y + b.height > s.y && b.x >= s.x + s.width - 2)
					hide(node);
			}
		}
		var body:Rectangle = null;
		for (i in 0...15) {
			var frame = NativeUI.child(grid, "slot_" + i);
			if (frame != null)
				body = body == null ? frame.getBounds(root) : body.union(frame.getBounds(root));
		}
		var addStorage = NativeUI.child(grid, "add_storage_button");
		var pagination = NativeUI.child(grid, "pagination");
		if (body == null || addStorage == null || pagination == null)
			throw "Native storage grid is unavailable";
		body = body.union(addStorage.getBounds(root));
		body.x = top.x - 18;
		body.width = top.width + 36;
		var bottomEdge = body.y + body.height + 14;
		body.y = top.y + top.height * 0.20;
		body.height = bottomEdge - body.y;
		windowArea = body.clone();
		gridBackdrop = new Sprite();
		root.addChild(gridBackdrop);
		root.setChildIndex(gridBackdrop, root.getChildIndex(grid));
		ui.wood(gridBackdrop, body);

		var pad = top.width * 0.025;
		var gap = top.width * 0.026;
		var width = top.width - pad * 2;
		var barH = top.height * 0.30;
		var rowH = top.height * 0.25;
		var ribbonWidth = Math.min(width * 0.52, 340.);
		ui.ribbon(layer, new Rectangle(top.x + (top.width - ribbonWidth) / 2, top.y, ribbonWidth, barH), "SELL WEAPONS");
		// Two filter rows in the space of the planner's two button rows: HERO first, then TYPE / RARITY / LEVEL.
		var third = (width - gap * 2) / 3;
		var heroY = top.y + barH + 4;
		var heroH = Math.round(rowH * 1.2);
		var filterY = heroY + heroH + 10;
		var heroW = third * 1.15;
		heroDrop = new MultiDropdown(ui, layer, new Rectangle(top.x + (top.width - heroW) / 2, heroY, heroW, heroH), "HERO", ["ALL"], heroesChanged);
		heroDrop.decorate = heroPortrait;
		typeDrop = new MultiDropdown(ui, layer, new Rectangle(top.x + pad, filterY, third, rowH), "TYPE", ["ALL"], filtersChanged);
		rarityDrop = new MultiDropdown(ui, layer, new Rectangle(top.x + pad + third + gap, filterY, third, rowH), "RARITY",
			["ALL", "COMMON", "UNCOMMON", "RARE", "LEGENDARY"], filtersChanged);
		rarityDrop.paint = Rarity.paintLabel;
		levelDrop = new MultiDropdown(ui, layer, new Rectangle(top.x + pad + 2 * (third + gap), filterY, third, rowH), "LEVEL", ["ALL"], filtersChanged);

		// Bottom row: "SELECT" over ALL / NONE on the left, CANCEL / SELL on the right.
		var bottom = addStorage.getBounds(root);
		hide(addStorage);
		var bh = bottom.height * 0.72;
		var by = bottom.y + bottom.height - bh;
		var bw = (width - gap * 3) / 4;
		var x0 = top.x + pad;
		var subtitle = ui.text(layer, "SELECT", new Rectangle(x0, by - bottom.height * 0.5, bw * 2 + gap, bottom.height * 0.5), 0xFFE68C);
		subtitle.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1)];
		add("ALL", new Rectangle(x0, by, bw, bh), selectAll);
		add("NONE", new Rectangle(x0 + bw + gap, by, bw, bh), selectNone);
		add("CANCEL", new Rectangle(x0 + 2 * (bw + gap), by, bw, bh), close, true);
		add("SELL", new Rectangle(x0 + 3 * (bw + gap), by, bw, bh), askSell);

		var pb = pagination.getBounds(root);
		pb.x = top.x + pad;
		pb.width = width;
		pb.height *= 0.72;
		// Leave room for the SELECT subtitle under the page row.
		pb.y = Math.min(pb.y, by - bottom.height * 0.5 - pb.height - 2);
		hide(pagination);
		add("PREVIOUS", new Rectangle(pb.x, pb.y, pb.width * 0.22, pb.height), function() {
			if (page > 0) {
				page--;
				render();
			}
		});
		add("NEXT", new Rectangle(pb.x + pb.width * 0.78, pb.y, pb.width * 0.22, pb.height), function() {
			if ((page + 1) * 15 < shown.length) {
				page++;
				render();
			}
		});
		pageLabel = ui.text(layer, "PAGE 1 / 1", new Rectangle(pb.x + pb.width * 0.24, pb.y, pb.width * 0.52, pb.height), 0xFFE68C);
		var pageFormat = pageLabel.defaultTextFormat;
		pageFormat.size = Math.round(cast(pageFormat.size, Float) * 1.3);
		pageLabel.defaultTextFormat = pageFormat;
		pageLabel.setTextFormat(pageFormat);
		pageCenter = pb.x + pb.width / 2;
		pageMiddle = pb.y + pb.height / 2;

		// The item card on the right shows the selection summary instead of the native card.
		var card = NativeUI.clipChild(root, "item_card");
		if (card != null) {
			var bg = NativeUI.child(card, "bg");
			summaryArea = (bg == null ? card : bg).getBounds(root);
			summaryArea.y = body.y;
			summaryArea.height = body.height * 0.95;
			var panel = new Sprite();
			layer.addChild(panel);
			ui.wood(panel, summaryArea);
			summary = new Sprite();
			layer.addChild(summary);
		}

		var natives:openfl.Vector<UIInventoryItem> = cast Reflect.field(inv, "mItems");
		for (i in 0...15) {
			var parent = NativeUI.clipChild(grid, "slot_" + i);
			if (parent == null)
				throw "Native storage cell unavailable";
			if (natives != null && i < natives.length) {
				var original = natives[i];
				original.root.dispatchEvent(new MouseEvent("rollOut"));
				original.root.filters = [];
				original.deSelect();
				hide(original.root);
			}
			// The native press callback runs only for a controller press; mouse clicks use the CLICK handler below.
			var cell:UIInventoryItem = null;
			cell = new UIInventoryItem(native.facade(), parent, ui.asset.getClass("inv_slot"), ui.asset.getClass("DR_weapon_tooltip"),
				function(_:account.InventoryBaseInfo) {
					if (cell != null && cell.info != null)
						toggle(Std.string(cell.info.databaseId));
				});
			cell.draggable = false;
			cell.root.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) e.stopImmediatePropagation(), true, 1000);
			cell.root.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) e.stopImmediatePropagation(), false, 1000);
			var selectedCell = cell;
			cell.root.addEventListener(MouseEvent.CLICK, function(e:MouseEvent) {
				e.stopImmediatePropagation();
				if (selectedCell.info != null)
					toggle(Std.string(selectedCell.info.databaseId));
			}, false, 1000);
			cells.push(cell);
			cardViews.push(null);
		}
		hide(NativeUI.child(root, "item_card"));
		hide(NativeUI.child(root, "inv_chests"));
		hide(NativeUI.child(root, "inv_consumable"));
		hide(NativeUI.child(root, "booster_card"));
		concealStage = root.stage;
		if (concealStage != null) {
			concealStage.addEventListener(Event.EXIT_FRAME, conceal, false, -1000);
			concealStage.addEventListener(Event.RENDER, conceal, false, -1000);
		}
	}

	/** Native refreshes re-show inventory parts after our frame tick; hide them again before drawing. */
	function conceal(_:Event):Void {
		if (!open || inv == null)
			return;
		for (v in hidden)
			if (v.node != null && v.node.visible)
				v.node.visible = false;
		var originals:openfl.Vector<UIInventoryItem> = cast Reflect.field(inv, "mItems");
		if (originals != null)
			for (value in originals)
				if (value != null && value.root != null && value.root.visible)
					hide(value.root);
		if (concealStage != null)
			concealStage.invalidate();
	}

	function maintain():Void {
		if (layer != null && layer.parent == root)
			root.setChildIndex(layer, root.numChildren - 1);
		for (cell in cells)
			if (cell.root != null && cell.root.parent != null)
				cell.root.parent.setChildIndex(cell.root, cell.root.parent.numChildren - 1);
		for (i in 0...15) {
			var holder = NativeUI.child(grid, "slot_" + i);
			if (holder != null)
				holder.visible = true;
		}
		for (v in hidden)
			if (v.node != null)
				v.node.visible = false;
	}

	/** Links all visible window controls for controller navigation; an open filter list keeps focus. */
	function linkController():Void {
		var targets:Array<Dynamic> = [];
		var lists = [heroDrop, typeDrop, rarityDrop, levelDrop];
		try {
			// The sold popup is the game's own: it handles the controller itself.
			if (soldPopup != null)
				return;
			if (popup != null) {
				for (b in popup.buttons)
					targets.push(b);
				Navigator.link(targets);
				return;
			}
			for (d in lists)
				if (d != null && d.isOpen) {
					for (b in d.buttons)
						targets.push(b);
					Navigator.link(targets);
					return;
				}
			for (b in controls)
				targets.push(b);
			for (d in lists)
				if (d != null)
					targets.push(d.trigger);
			for (i in 0...cells.length) {
				var cell = cells[i];
				if (cell == null || cell.info == null)
					continue;
				var view = i < cardViews.length ? cardViews[i] : null;
				var style = view == null ? null : view.style;
				// The game allows each interaction to be set once: bind only when this card's look changed.
				while (linkedStyles.length <= i)
					linkedStyles.push(null);
				if (linkedStyles[i] != style) {
					cell.clearNavigationAndInteractions();
					if (style != null) {
						var bound = style;
						cell.navigationSelectedInteraction = function() bound.setHover(true);
						cell.navigationSetToUnselectedInteraction = function() bound.setHover(false);
					}
					linkedStyles[i] = style;
				}
				targets.push(cell);
			}
			Navigator.link(targets);
		} catch (error:Dynamic) {
			// Controller navigation is optional; mouse use is unaffected.
			ErrorLog.report("Could not link the sell window for the controller", error);
		}
	}

	// ------------------------------------------------------------------ list and filters

	/** Reads storage again (after a sale or an inventory update) and keeps only still-owned choices. */
	function refreshList():Void {
		all = native.storage();
		all.sort(function(a, b) {
			var ra:Int = a.rarity.Id;
			var rb:Int = b.rarity.Id;
			if (ra != rb)
				return ra - rb;
			var la:Int = cast a.requiredLevel;
			var lb:Int = cast b.requiredLevel;
			if (la != lb)
				return la - lb;
			return Reflect.compare(Std.string(a.databaseId), Std.string(b.databaseId));
		});
		var owned = [for (w in all) Std.string(w.databaseId)];
		chosen = [for (uid in chosen) if (owned.indexOf(uid) >= 0) uid];
		heroes = native.heroes();
		if (heroDrop != null)
			heroDrop.setOptions(["ALL"].concat([for (a in heroes) Native.heroName(a)]));
		updateOptions();
		filter();
	}

	/**
	 * TYPE, RARITY and LEVEL offer only what storage holds for the chosen heroes (everything while HERO is ALL).
	 * They do not narrow each other, even when a combination has no weapon.
	 */
	function updateOptions():Void {
		var pool = [for (w in all) if (heroAccepts(w)) w];
		var types:Array<String> = [];
		var mainOf = new Map<String, String>();
		var rarities:Array<Int> = [];
		var ranges:Array<Int> = [];
		for (w in pool) {
			var t = typeName(w);
			if (types.indexOf(t) < 0) {
				types.push(t);
				mainOf.set(t, w.gmWeaponItem.MasterType);
			}
			if (rarities.indexOf(w.rarity.Id) < 0)
				rarities.push(w.rarity.Id);
			var range = rangeOf(w);
			if (ranges.indexOf(range) < 0)
				ranges.push(range);
		}
		// Grouped by main type (all runes together), then by name.
		types.sort(function(a, b) {
			var byMain = Reflect.compare(mainOf.get(a), mainOf.get(b));
			return byMain != 0 ? byMain : Reflect.compare(a, b);
		});
		rarities.sort(function(a, b) return a - b);
		ranges.sort(function(a, b) return a - b);
		if (typeDrop != null)
			typeDrop.setOptions(["ALL"].concat(types));
		if (rarityDrop != null)
			rarityDrop.setOptions(["ALL"].concat([for (id in rarities) Rarity.name(id)]));
		if (levelDrop != null)
			levelDrop.setOptions(["ALL"].concat([for (i in ranges) rangeName(i)]));
	}

	/**
	 * A small portrait of the hero with a golden glow at the right of its option row (not on ALL), and on the
	 * HERO button while exactly one hero is chosen.
	 */
	function heroPortrait(button:UIButton, index:Int, width:Float, height:Float):Void {
		var old = button.root.getChildByName("heroPortrait");
		if (old != null)
			button.root.removeChild(old);
		if (index < 1 || index - 1 >= heroes.length)
			return;
		var hero = heroes[index - 1];
		var side = Math.round(height * 0.64);
		var holder = new Sprite();
		holder.name = "heroPortrait";
		holder.mouseEnabled = false;
		holder.mouseChildren = false;
		holder.x = width - side - 9;
		holder.y = (height - side) / 2;
		holder.filters = [new openfl.filters.GlowFilter(0xFFD534, 0.95, 6, 6, 2.2, 1)];
		button.root.addChild(holder);
		// Center the name in the room left of the portrait.
		var label = button.label;
		var room = width - side - 14;
		if (label != null)
			label.x = Math.max(4, (room - label.width) / 2);
		try {
			hero.loadHeroIcon(function(icon:Dynamic) {
				var art:DisplayObject = Std.downcast(icon, DisplayObject);
				if (art == null || holder.parent == null)
					return;
				var clip = Std.downcast(art, MovieClip);
				if (clip != null)
					clip.gotoAndStop(1);
				var b = art.getBounds(art);
				var scale = side / Math.max(1, Math.max(b.width, b.height));
				art.scaleX = art.scaleY = scale;
				art.x = (side - b.width * scale) / 2 - b.x * scale;
				art.y = (side - b.height * scale) / 2 - b.y * scale;
				holder.addChild(art);
			});
		} catch (error:Dynamic) {
			ErrorLog.report("Could not load a hero portrait", error);
		}
	}

	function heroesChanged():Void {
		updateOptions();
		filtersChanged();
	}

	function filtersChanged():Void {
		page = 0;
		shown = [for (w in all) if (matches(w)) w];
		// Weapons outside the new filters are unselected, so SELL only takes what the filters show.
		var visible = [for (w in shown) Std.string(w.databaseId)];
		chosen = [for (uid in chosen) if (visible.indexOf(uid) >= 0) uid];
		filter();
	}

	/**
	 * The weapon's sub-type, exactly as the item card shows it under LEVEL (e.g. FLAME WALL RUNE): the game text
	 * WEAPON_ITEM_NAME for the weapon item, not the full name with modifier words, nor the main type (FIRE RUNE).
	 */
	static function typeName(w:ItemInfo):String {
		var name:String = null;
		try
			name = facade.GameMasterLocale.getGameMasterSubString("WEAPON_ITEM_NAME", w.gmWeaponItem.Constant)
		catch (error:Dynamic)
			ErrorLog.report("Could not read a weapon sub-type", error);
		if (name == null || StringTools.trim(name) == "")
			name = StringTools.replace(StringTools.replace(w.gmWeaponItem.MasterType, "_TYPE", ""), "_", " ");
		return StringTools.trim(name).toUpperCase();
	}

	/** Level group: 0 for 1-10, 1 for 11-20, ... */
	static function rangeOf(w:ItemInfo):Int {
		var level:Int = cast w.requiredLevel;
		return Std.int(Math.max(0, Math.ceil(level / 10) - 1));
	}

	static function rangeName(i:Int):String
		return (i * 10 + 1) + "-" + ((i + 1) * 10);

	/** Any chosen hero can use the weapon (always true while HERO is ALL). */
	function heroAccepts(w:ItemInfo):Bool {
		if (heroDrop == null || heroDrop.all)
			return true;
		var names = heroDrop.selectedNames();
		for (a in heroes)
			if (names.indexOf(Native.heroName(a)) >= 0 && native.heroCanUse(a, w))
				return true;
		return false;
	}

	function matches(w:ItemInfo):Bool {
		return heroAccepts(w) && typeDrop.acceptsName(typeName(w)) && rarityDrop.acceptsName(Rarity.name(w.rarity.Id))
			&& levelDrop.acceptsName(rangeName(rangeOf(w)));
	}

	function filter():Void {
		shown = [for (w in all) if (matches(w)) w];
		page = Std.int(Math.max(0, Math.min(page, Math.ceil(shown.length / 15) - 1)));
		render();
	}

	function render():Void {
		if (!open || cells.length != 15)
			return;
		for (i in 0...15)
			drawCell(i);
		if (pageLabel != null) {
			pageLabel.text = "PAGE " + (page + 1) + " / " + Std.int(Math.max(1, Math.ceil(shown.length / 15)));
			pageLabel.width = pageLabel.textWidth + 8;
			pageLabel.height = pageLabel.textHeight + 4;
			pageLabel.x = pageCenter - pageLabel.width / 2;
			pageLabel.y = pageMiddle - pageLabel.height / 2;
		}
		drawSummary();
	}

	function drawCell(i:Int):Void {
		try {
			renderCell(i);
		} catch (error:Dynamic) {
			ErrorLog.report("Could not draw a sell window card", error);
			if (cardViews[i] != null)
				try
					cardViews[i].dispose()
				catch (cleanup:Dynamic)
					ErrorLog.report("Could not hide a failed card", cleanup);
			cardViews[i] = null;
			cells[i].root.visible = false;
		}
	}

	function renderCell(i:Int):Void {
		var index = page * 15 + i;
		var cell = cells[i];
		if (index >= shown.length) {
			cell.root.visible = false;
			if (cardViews[i] != null)
				cardViews[i].dispose();
			cardViews[i] = null;
			return;
		}
		var info = shown[index];
		if (cell.info != info)
			cell.info = info;
		cell.root.visible = true;
		cell.draggable = false;
		cell.equippable = 1;
		var view = cardViews[i];
		var details = showCardDetails();
		if (view != null && view.key != CardVisual.keyFor(info, details)) {
			view.dispose();
			view = null;
		}
		if (view == null) {
			var boundCell = cell;
			view = new CardVisual(ui, native, cell, null, inv, function(uid:String) toggle(uid), function() {
				return boundCell.info != null && chosen.indexOf(Std.string(boundCell.info.databaseId)) >= 0;
			}, details);
		}
		cardViews[i] = view;
		view.refresh();
	}

	/** The summary card: selected count per rarity and the coins they bring. */
	function drawSummary():Void {
		if (summary == null || summaryArea == null)
			return;
		while (summary.numChildren > 0)
			summary.removeChildAt(0);
		var counts = [0, 0, 0, 0, 0];
		var income = 0.;
		for (uid in chosen) {
			var it = native.item(uid);
			if (it == null)
				continue;
			counts[it.rarity.Id]++;
			income += it.sellCoins;
		}
		var line = Math.max(30., Math.min(44., summaryArea.height * 0.095));
		var x = summaryArea.x + summaryArea.width * 0.08;
		var w = summaryArea.width * 0.84;
		var y = summaryArea.y + summaryArea.height * 0.08;
		var title = ui.text(summary, "SELECTED: " + chosen.length, new Rectangle(x, y, w, line * 1.2), 0xFFE68C);
		title.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1)];
		y += line * 1.6;
		for (id in 1...5) {
			var row = ui.text(summary, counts[id] + " " + Rarity.title(id).toUpperCase(), new Rectangle(x, y, w, line), Rarity.color(id));
			row.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1)];
			y += line * 1.15;
		}
		y += line * 0.5;
		var money = ui.text(summary, "INCOME: " + Rarity.grouped(income), new Rectangle(x, y, w, line * 1.1), 0xFFD534);
		money.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1)];
		var coin = SellPopup.coinIcon(ui, summary, line);
		if (coin != null) {
			var total = money.width + 4 + coin.width;
			money.x = x + (w - total) / 2;
			coin.x = money.x + money.width + 4;
			coin.y = money.y + (money.height - coin.height) / 2;
		}
		if (selling != null) {
			y += line * 1.8;
			var progress = ui.text(summary, "SELLING " + selling.done + " / " + selling.total, new Rectangle(x, y, w, line), 0xFFFFFF);
			progress.filters = [new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1)];
		}
	}

	// ------------------------------------------------------------------ selection

	function toggle(uid:String):Void {
		if (selling != null || popup != null || soldPopup != null)
			return;
		var at = chosen.indexOf(uid);
		if (at >= 0)
			chosen.splice(at, 1);
		else
			chosen.push(uid);
		render();
	}

	/** Selects every weapon that matches the filters, on every page. */
	function selectAll():Void {
		for (w in shown) {
			var uid = Std.string(w.databaseId);
			if (chosen.indexOf(uid) < 0)
				chosen.push(uid);
		}
		render();
	}

	function selectNone():Void {
		chosen = [];
		render();
	}

	// ------------------------------------------------------------------ selling

	function askSell():Void {
		var items = [for (uid in chosen) native.item(uid)].filter(function(it) return it != null && !it.isEquipped && it.avatarId == 0);
		if (items.length == 0) {
			notify("SELECT THE WEAPONS TO SELL FIRST.", false);
			return;
		}
		var counts = [0, 0, 0, 0, 0];
		var income = 0.;
		for (it in items) {
			counts[it.rarity.Id]++;
			income += it.sellCoins;
		}
		var ids = [for (it in items) Std.string(it.databaseId)];
		popup = new SellPopup(ui, layer, screenArea(), counts, income, function() {
			pendingAction = function() {
				closePopup();
				startSelling(ids);
			};
		}, function() {
			pendingAction = closePopup;
		});
	}

	/** The whole game screen in the window layer's space, so the popup sits in the middle of the screen. */
	function screenArea():Rectangle {
		var stage = layer == null ? null : layer.stage;
		if (stage == null)
			return windowArea;
		var a = layer.globalToLocal(new openfl.geom.Point(0, 0));
		var b = layer.globalToLocal(new openfl.geom.Point(stage.stageWidth, stage.stageHeight));
		return new Rectangle(a.x, a.y, b.x - a.x, b.y - a.y);
	}

	function closePopup():Void {
		if (popup != null)
			popup.dispose();
		popup = null;
		closeSold();
	}

	function closeSold():Void {
		if (soldPopup != null)
			soldPopup.dispose();
		soldPopup = null;
	}

	function startSelling(ids:Array<String>):Void {
		var seller:Seller = null;
		seller = new Seller(native, ids, function(sold:Int, coins:Float, failed:Int) {
			selling = null;
			if (sellProgress != null)
				sellProgress.close();
			sellProgress = null;
			var text = "SOLD " + sold + " WEAPON" + (sold == 1 ? "" : "S") + " FOR " + Rarity.grouped(coins) + " COINS";
			if (failed > 0)
				text += "\n" + failed + " COULD NOT BE SOLD";
			ctx.log(text.split("\n").join(" / "));
			if (open)
				refreshList();
			showSold(seller.soldItems, coins, failed, text);
		}, function() {
			if (sellProgress != null && seller != null)
				sellProgress.update(seller.done, seller.total);
			if (open)
				drawSummary();
		}, function(line:String) ctx.log(line));
		selling = seller;
		sellProgress = new SellProgress(native.facade(), ids.length, function() {
			if (seller != null)
				seller.stop();
		});
		drawSummary();
	}

	/** The result popup with every sold weapon; the toast only when the window has closed meanwhile. */
	function showSold(items:Array<account.ItemInfo>, coins:Float, failed:Int, text:String):Void {
		if (!open || layer == null) {
			notify(text, failed == 0);
			return;
		}
		closePopup();
		try {
			soldPopup = new SoldPopup(native.facade(), inv, items, coins, failed, function() {
				soldPopup = null;
			});
		} catch (error:Dynamic) {
			ErrorLog.report("Could not show the sold weapons", error);
			closePopup();
			notify(text, failed == 0);
		}
	}

	// ------------------------------------------------------------------ closing

	public function close():Void {
		if (!open)
			return;
		open = false;
		cleanup();
		if (bag != null)
			ui.focus(bag.button);
	}

	function cleanup():Void {
		if (concealStage != null) {
			concealStage.removeEventListener(Event.EXIT_FRAME, conceal);
			concealStage.removeEventListener(Event.RENDER, conceal);
		}
		concealStage = null;
		closePopup();
		for (view in cardViews)
			if (view != null)
				try
					view.dispose()
				catch (error:Dynamic)
					ErrorLog.report("Could not clean up a sell window card", error);
		cardViews = [];
		linkedStyles = [];
		if (gridBackdrop != null && gridBackdrop.parent != null)
			gridBackdrop.parent.removeChild(gridBackdrop);
		gridBackdrop = null;
		for (d in [heroDrop, typeDrop, rarityDrop, levelDrop])
			if (d != null)
				d.dispose();
		heroDrop = null;
		typeDrop = null;
		rarityDrop = null;
		levelDrop = null;
		for (cell in cells) {
			if (cell.root != null && cell.root.parent != null)
				cell.root.parent.removeChild(cell.root);
			cell.destroy();
		}
		cells = [];
		for (button in controls)
			button.destroy();
		controls = [];
		for (v in hidden)
			if (v.node != null)
				v.node.visible = v.visible;
		hidden = [];
		if (marker != null && marker.parent != null)
			marker.parent.removeChild(marker);
		marker = null;
		if (layer != null && layer.parent != null)
			layer.parent.removeChild(layer);
		layer = null;
		summary = null;
		pageLabel = null;
		pendingAction = null;
		if (inv != null && inv.root != null && inv.root.stage != null)
			inv.refresh(false);
	}

	function detach():Void {
		if (open)
			close();
		if (overlays != null)
			overlays.dispose();
		overlays = null;
		if (bag != null)
			bag.dispose();
		bag = null;
		inv = null;
		root = null;
		grid = null;
		if (ui != null)
			ui.dispose();
		ui = null;
	}

	public function dispose():Void {
		if (selling != null)
			selling.stop();
		selling = null;
		if (sellProgress != null)
			sellProgress.close();
		sellProgress = null;
		closeSold();
		detach();
	}
}
