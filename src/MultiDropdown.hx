package mods.inventory_merchant;

import brain.uI.UIButton;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.filters.GlowFilter;
import openfl.geom.Rectangle;

/**
 * Filter list that allows several options at once. Option 0 is ALL.
 * Clicking an option toggles it and keeps the list open; ALL clears the others and closes the list.
 * A click outside the list closes it. Every change is reported at once.
 */
class MultiDropdown {
	var ui:NativeUI;
	var parent:Sprite;
	var bounds:Rectangle;
	var prefix:String;
	var options:Array<String>;
	var changed:Void->Void;
	var popup:Sprite;
	var marks:Array<Sprite> = [];

	/** Optional text styling for an option or caption (its text and option name, e.g. rarity colors). */
	public var paint:(openfl.text.TextField, String) -> Void = null;

	/**
	 * Optional extra art for an option row (its button, option index and row size), e.g. hero portraits.
	 * Also called for the trigger with the single chosen option, or -1 when none or several are chosen.
	 */
	public var decorate:(UIButton, Int, Float, Float) -> Void = null;

	public var trigger(default, null):UIButton;
	public var buttons(default, null):Array<UIButton> = [];

	/** Selected option indexes; [0] means ALL. */
	public var selected(default, null):Array<Int> = [0];

	public var isOpen(get, never):Bool;

	function get_isOpen():Bool
		return popup != null;

	public function new(ui:NativeUI, parent:Sprite, bounds:Rectangle, prefix:String, options:Array<String>, changed:Void->Void) {
		this.ui = ui;
		this.parent = parent;
		this.bounds = bounds;
		this.prefix = prefix;
		this.options = options;
		this.changed = changed;
		trigger = ui.button(parent, prefix + ": ALL", bounds, function() {
			if (popup == null)
				open();
			else
				close();
		}, false);
	}

	public var all(get, never):Bool;

	function get_all():Bool
		return selected.length == 0 || selected.indexOf(0) >= 0;

	/** Replaces the option names (ALL first); choices are kept by name, and ones no longer offered are dropped. */
	public function setOptions(values:Array<String>):Void {
		var names = selectedNames();
		options = values;
		selected = [];
		for (i in 1...options.length)
			if (names.indexOf(options[i]) >= 0)
				selected.push(i);
		if (selected.length == 0)
			selected = [0];
		caption();
		if (popup != null)
			open();
	}

	/** Names of the chosen options; empty while ALL is chosen. */
	public function selectedNames():Array<String>
		return all ? [] : [for (i in selected) if (i > 0 && i < options.length) options[i]];

	/** Whether the option with this name is chosen (always true while ALL is chosen). */
	public function acceptsName(name:String):Bool
		return all || selectedNames().indexOf(name) >= 0;

	/** Whether option i is chosen (always true while ALL is chosen). */
	public function accepts(i:Int):Bool
		return all || selected.indexOf(i) >= 0;

	function caption():Void {
		var text = if (all) "ALL" else if (selected.length == 1) options[selected[0]] else selected.length + " SELECTED";
		NativeUI.caption(trigger, prefix + ": " + text);
		if (paint != null)
			paint(trigger.label, all ? "ALL" : selected.length == 1 ? options[selected[0]] : "");
		if (decorate != null)
			decorate(trigger, !all && selected.length == 1 ? selected[0] : -1, bounds.width, bounds.height);
	}

	function pick(i:Int):Void {
		if (i == 0) {
			selected = [0];
			caption();
			close();
			changed();
			return;
		}
		var next = [for (s in selected) if (s != 0) s];
		var at = next.indexOf(i);
		if (at >= 0)
			next.splice(at, 1);
		else
			next.push(i);
		next.sort(function(a, b) return a - b);
		selected = next.length == 0 ? [0] : next;
		caption();
		paintMarks();
		changed();
	}

	public function open():Void {
		var reopen = popup != null;
		removePopup();
		popup = new Sprite();
		parent.addChild(popup);
		// Catches clicks outside the list before they reach the cards, and closes it.
		var shield = new Sprite();
		popup.addChild(shield);
		shield.graphics.beginFill(0, 0.01);
		shield.graphics.drawRect(bounds.x - 4000, bounds.y - 4000, 8000, 8000);
		shield.graphics.endFill();
		shield.addEventListener(MouseEvent.CLICK, function(e:MouseEvent) {
			e.stopImmediatePropagation();
			close();
		});
		var optionH = optionHeight();
		var row = optionH + 6;
		var menu = new Sprite();
		popup.addChild(menu);
		// The scroll area starts 8 px out (room for the glow), which draws the rows 8 px in: offset the menu back.
		menu.x = bounds.x - 8;
		menu.y = bounds.y + bounds.height + 8 - 8;
		var shown = Std.int(Math.min(9, options.length));
		// Room around the rows so the selection glow is not cut off.
		menu.scrollRect = new Rectangle(-8, -8, bounds.width + 16, shown * row + 16);
		var content = new Sprite();
		menu.addChild(content);
		var scroll = 0.;
		menu.addEventListener(MouseEvent.MOUSE_WHEEL, function(e:MouseEvent) {
			e.stopImmediatePropagation();
			scroll = Math.max(0, Math.min((options.length - shown) * row, scroll - e.delta * row));
			content.y = -scroll;
		});
		marks = [];
		for (i in 0...options.length) {
			var option = i;
			var mark = new Sprite();
			mark.mouseEnabled = false;
			mark.mouseChildren = false;
			content.addChild(mark);
			marks.push(mark);
			buttons.push(ui.button(content, options[option], new Rectangle(0, row * i + 1, bounds.width, optionH), function() pick(option), false));
			if (paint != null)
				paint(buttons[buttons.length - 1].label, options[option]);
			if (decorate != null)
				decorate(buttons[buttons.length - 1], option, bounds.width, optionH);
		}
		paintMarks();
		if (!reopen)
			ui.focus(buttons[0]);
	}

	/** Chosen rows get a golden glowing frame drawn above the button. */
	function paintMarks():Void {
		var optionH = optionHeight();
		var row = optionH + 6;
		for (i in 0...marks.length) {
			var mark = marks[i];
			var g = mark.graphics;
			g.clear();
			var on = all ? i == 0 : selected.indexOf(i) >= 0;
			if (!on) {
				mark.filters = [];
				continue;
			}
			g.lineStyle(3, 0xFFE330);
			g.drawRoundRect(-1, row * i, bounds.width + 2, optionH + 2, NativeUI.BUTTON_CORNER + 2, NativeUI.BUTTON_CORNER + 2);
			mark.filters = [new GlowFilter(0xFFD534, 1, 10, 10, 3, 1)];
			// Keep the frame above its button.
			if (mark.parent != null)
				mark.parent.setChildIndex(mark, mark.parent.numChildren - 1);
		}
	}

	/** List rows have the same height as the trigger button. */
	function optionHeight():Float
		return bounds.height;

	function removePopup():Void {
		for (b in buttons)
			b.destroy();
		buttons = [];
		marks = [];
		if (popup != null && popup.parent != null)
			popup.parent.removeChild(popup);
		popup = null;
	}

	public function close():Void {
		var wasOpen = popup != null;
		removePopup();
		if (wasOpen)
			ui.focus(trigger);
	}

	public function dispose():Void {
		removePopup();
		if (trigger.root != null && trigger.root.parent != null)
			trigger.root.parent.removeChild(trigger.root);
		trigger.destroy();
	}
}
