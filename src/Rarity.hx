package mods.inventory_merchant;

/** Weapon rarity ids 1-4 with the same names and colors as Chest Hunter's messages. */
class Rarity {
	public static var NAMES = ["", "COMMON", "UNCOMMON", "RARE", "LEGENDARY"];

	public static function name(id:Int):String
		return id >= 1 && id <= 4 ? NAMES[id] : "UNKNOWN";

	/** "Common", "Uncommon", ... for sentences. */
	public static function title(id:Int):String {
		var n = name(id);
		return n.charAt(0) + n.substr(1).toLowerCase();
	}

	public static function color(id:Int):Int {
		return switch (id) {
			case 4: 0xB45CFF;
			case 3: 0xFFC21A;
			case 2: 0x42A5FF;
			default: 0xD9A066;
		}
	}

	/** 1234567 -> "1,234,567". */
	public static function grouped(value:Float):String {
		var s = Std.string(Std.int(value));
		var out = "";
		var count = 0;
		var i = s.length - 1;
		while (i >= 0) {
			var c = s.charAt(i);
			if (count > 0 && count % 3 == 0 && c != "-")
				out = "," + out;
			out = c + out;
			count++;
			i--;
		}
		return out;
	}

	/** ALL in the colors of the better rarities: uncommon blue, rare gold, legendary purple. */
	static var ALL_COLORS = [0x42A5FF, 0xFFC21A, 0xB45CFF];

	/** A lighter shade of a color, for its glow. */
	static function light(c:Int):Int {
		var r = (c >> 16) & 0xFF;
		var g = (c >> 8) & 0xFF;
		var b = c & 0xFF;
		return ((r + Std.int((255 - r) * 0.45)) << 16) | ((g + Std.int((255 - g) * 0.45)) << 8) | (b + Std.int((255 - b) * 0.45));
	}

	static function outline():openfl.filters.GlowFilter
		return new openfl.filters.GlowFilter(0x000000, 1, 2, 2, 8, 1);

	/** Colors each letter of `word` starting at `at`. */
	static function colorWord(field:openfl.text.TextField, word:String, at:Int):Void {
		var id = NAMES.indexOf(word);
		for (i in 0...word.length) {
			var format = field.getTextFormat(at + i, at + i + 1);
			format.color = word == "ALL" ? ALL_COLORS[i % ALL_COLORS.length] : color(id);
			field.setTextFormat(format, at + i, at + i + 1);
		}
	}

	/**
	 * Rarity names in their colors with a glow in a lighter shade; ALL in blue, gold and purple letters.
	 * Only the rarity word glows: on the trigger ("RARITY: RARE") the word is drawn again over the caption in
	 * its own field, since a filter always covers a whole field. Other text keeps the plain black outline.
	 */
	public static function paintLabel(field:openfl.text.TextField, option:String):Void {
		var parent = field.parent;
		if (parent != null) {
			var old = parent.getChildByName("rarityWord");
			if (old != null)
				parent.removeChild(old);
		}
		var id = NAMES.indexOf(option);
		var word = option == "ALL" || id >= 1 ? option : null;
		var at = word == null ? -1 : field.text.lastIndexOf(word);
		if (at < 0) {
			field.filters = [outline()];
			return;
		}
		colorWord(field, word, at);
		var glow = new openfl.filters.GlowFilter(word == "ALL" ? 0xFFE38A : light(color(id)), 0.9, 8, 8, 2, 1);
		if (at == 0 || parent == null) {
			field.filters = [outline(), glow];
			return;
		}
		field.filters = [outline()];
		var box = field.getCharBoundaries(at);
		if (box == null)
			return;
		var copy = new openfl.text.TextField();
		copy.name = "rarityWord";
		copy.embedFonts = field.embedFonts;
		copy.selectable = false;
		copy.mouseEnabled = false;
		copy.defaultTextFormat = field.getTextFormat(at, at + 1);
		copy.text = word;
		colorWord(copy, word, 0);
		copy.autoSize = "left";
		copy.scaleX = field.scaleX;
		copy.scaleY = field.scaleY;
		copy.x = field.x + (box.x - 2) * field.scaleX;
		copy.y = field.y;
		copy.filters = [outline(), glow];
		parent.addChildAt(copy, parent.getChildIndex(field) + 1);
	}
}
