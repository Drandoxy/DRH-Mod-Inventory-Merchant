package mods.inventory_merchant;

import brain.uI.UIButton;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.filters.GlowFilter;
import openfl.geom.Rectangle;
import openfl.text.TextField;

/**
 * "Do you want to sell / 5 Common, / 2 Rare / weapons? / Income: 1,234 (coin)" with CANCEL and SELL.
 * Each rarity is one row in its Chest Hunter color; the income is golden.
 */
class SellPopup {
	var ui:NativeUI;
	var layer:Sprite;

	public var buttons(default, null):Array<UIButton> = [];

	public function new(ui:NativeUI, parent:DisplayObjectContainer, area:Rectangle, counts:Array<Int>, income:Float, confirm:Void->Void,
			cancel:Void->Void) {
		this.ui = ui;
		layer = new Sprite();
		parent.addChild(layer);
		// Dims and blocks everything behind the popup.
		var shield = new Sprite();
		layer.addChild(shield);
		shield.graphics.beginFill(0x000000, 0.55);
		shield.graphics.drawRect(area.x - 4000, area.y - 4000, 8000, 8000);
		shield.graphics.endFill();
		shield.addEventListener(MouseEvent.CLICK, function(e:MouseEvent) e.stopImmediatePropagation());
		shield.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent) e.stopImmediatePropagation());

		var rows:Array<{text:String, color:Int}> = [{text: "DO YOU WANT TO SELL", color: 0xFFFFFF}];
		var kinds = [for (id in 1...5) if (counts[id] > 0) id];
		for (k in 0...kinds.length) {
			var id = kinds[k];
			rows.push({text: counts[id] + " " + Rarity.title(id).toUpperCase() + (k < kinds.length - 1 ? "," : ""), color: Rarity.color(id)});
		}
		rows.push({text: "WEAPONS?", color: 0xFFFFFF});

		var width = Math.min(area.width * 0.8, 460.);
		var line = Math.max(26., Math.min(34., area.height * 0.06));
		var ribbonH = line * 1.6;
		var buttonH = line * 1.25;
		var height = ribbonH + line * 0.6 + rows.length * line + line * 0.5 + line * 1.2 + line * 0.7 + buttonH + line * 0.8;
		var box = new Rectangle(area.x + (area.width - width) / 2, area.y + (area.height - height) / 2, width, height);
		ui.wood(layer, box);
		var ribbonW = width * 0.78;
		ui.ribbon(layer, new Rectangle(box.x + (width - ribbonW) / 2, box.y - ribbonH * 0.45, ribbonW, ribbonH), "SELL WEAPONS");
		var y = box.y + ribbonH * 0.75;
		for (row in rows) {
			outlined(ui.text(layer, row.text, new Rectangle(box.x + 12, y, width - 24, line), row.color));
			y += line;
		}
		y += line * 0.5;
		// "Income: 1,234" in gold, the coin icon right after the number.
		var income = outlined(ui.text(layer, "INCOME: " + Rarity.grouped(income), new Rectangle(box.x + 12, y, width - 24, line * 1.2), 0xFFD534));
		var coin = coinIcon(ui, layer, line * 1.1);
		if (coin != null) {
			var total = income.width + 4 + coin.width;
			income.x = box.x + (width - total) / 2;
			coin.x = income.x + income.width + 4;
			coin.y = income.y + (income.height - coin.height) / 2;
		}
		y += line * 1.2 + line * 0.7;
		var bw = Math.min(width * 0.36, 170.);
		var gap = width * 0.06;
		var left = box.x + (width - bw * 2 - gap) / 2;
		buttons.push(ui.button(layer, "CANCEL", new Rectangle(left, y, bw, buttonH), cancel, true));
		buttons.push(ui.button(layer, "SELL", new Rectangle(left + bw + gap, y, bw, buttonH), confirm));
		ui.focus(buttons[1]);
	}

	static function outlined(field:TextField):TextField {
		field.filters = [new GlowFilter(0x000000, 1, 3, 3, 8, 1)];
		return field;
	}

	/** The town's coin icon, fitted to the line height; null if the artwork is unavailable. */
	public static function coinIcon(ui:NativeUI, parent:DisplayObjectContainer, side:Float):DisplayObject {
		try {
			var art = ui.clip("coin_icon");
			art.gotoAndStop(1);
			var holder = new Sprite();
			holder.mouseEnabled = false;
			holder.mouseChildren = false;
			holder.addChild(art);
			var b = art.getBounds(art);
			var scale = side / Math.max(1, Math.max(b.width, b.height));
			art.scaleX = art.scaleY = scale;
			art.x = -b.x * scale;
			art.y = -b.y * scale;
			parent.addChild(holder);
			return holder;
		} catch (error:Dynamic) {
			ErrorLog.report("Could not show the coin icon", error);
			return null;
		}
	}

	public function dispose():Void {
		for (b in buttons)
			b.destroy();
		buttons = [];
		if (layer.parent != null)
			layer.parent.removeChild(layer);
	}
}
