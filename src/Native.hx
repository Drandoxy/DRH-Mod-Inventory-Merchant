package mods.inventory_merchant;

import account.AvatarInfo;
import account.ItemInfo;
import facade.DBFacade;
import mods.api.Context;

/** Version-specific reads of the account inventory. */
class Native {
	public var ctx:Context;

	public function new(ctx:Context)
		this.ctx = ctx;

	public function facade():DBFacade
		return ctx.core.facade;

	public function item(uid:String):ItemInfo {
		var f = facade();
		if (f == null || f.dbAccountInfo == null || f.dbAccountInfo.inventoryInfo == null)
			return null;
		// A missing key gives the game's non-null "undefined" placeholder, not null.
		var raw:Dynamic = f.dbAccountInfo.inventoryInfo.items.itemFor(Std.parseInt(uid));
		return Std.isOfType(raw, ItemInfo) ? raw : null;
	}

	/** The account's heroes, sorted by name. */
	public function heroes():Array<AvatarInfo> {
		var result:Array<AvatarInfo> = [];
		var f = facade();
		if (f == null || f.dbAccountInfo == null || f.dbAccountInfo.inventoryInfo == null || f.dbAccountInfo.inventoryInfo.avatars == null)
			return result;
		var iter = f.dbAccountInfo.inventoryInfo.avatars.iterator();
		while (iter.hasNext()) {
			var raw:Dynamic = iter.next();
			if (!Std.isOfType(raw, AvatarInfo))
				continue;
			var a:AvatarInfo = raw;
			if (a.gmHero != null)
				result.push(a);
		}
		result.sort(function(x, y) return Reflect.compare(heroName(x), heroName(y)));
		return result;
	}

	public static function heroName(a:AvatarInfo):String
		return a == null || a.gmHero == null || a.gmHero.Name == null ? "" : a.gmHero.Name.toUpperCase();

	/** Whether this hero's class can use the weapon's type (the game's own equip rule). */
	public function heroCanUse(a:AvatarInfo, w:ItemInfo):Bool {
		var f = facade();
		return f != null && f.dbAccountInfo != null && a != null && w.gmWeaponItem != null
			&& f.dbAccountInfo.inventoryInfo.canAvatarEquipThisMasterType(a, w.gmWeaponItem.MasterType);
	}

	/** Every weapon in storage that no hero has equipped (rarity 1 common to 4 legendary). */
	public function storage():Array<ItemInfo> {
		var result:Array<ItemInfo> = [];
		var f = facade();
		if (f == null || f.dbAccountInfo == null || f.dbAccountInfo.inventoryInfo == null || f.dbAccountInfo.inventoryInfo.items == null)
			return result;
		var iter = f.dbAccountInfo.inventoryInfo.items.iterator();
		while (iter.hasNext()) {
			var it:ItemInfo = cast iter.next();
			if (it == null || it.gmWeaponItem == null || it.rarity == null)
				continue;
			if (it.rarity.Id < 1 || it.rarity.Id > 4)
				continue;
			if (it.isEquipped || it.avatarId != 0)
				continue;
			result.push(it);
		}
		return result;
	}
}
