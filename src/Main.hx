package mods.inventory_merchant;

import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import mods.api.Context;
import openfl.events.Event;
import town.InventoryTownSubState;

/**
 * Inventory Merchant: weapon cards in storage show their level and modifiers, and a money bag button on
 * the Loot tab opens a window to filter, select and sell many weapons at once.
 */
class Main extends mods.api.Mod {
	var ctx:Context;
	var native:Native;
	var merchant:Merchant;
	var toast:Toast;
	var inventoryState:State;
	var coreSubs:Array<modding.ModSubscription> = [];
	var alive = false;

	override public function init(context:Context):Void {
		ctx = context;
		ErrorLog.reset(function(message) context.log(message));
		native = new Native(ctx);
		coreSubs.push(ctx.core.onStateEnter(function(machine:StateMachine, state:State) {
			if (Std.isOfType(state, InventoryTownSubState))
				inventoryState = state;
		}));
		coreSubs.push(ctx.core.onStateExit(function(machine:StateMachine, state:State) {
			if (state == inventoryState) {
				if (merchant != null)
					merchant.tick(null);
				inventoryState = null;
			}
		}));
	}

	override public function ready(context:Context):Void {
		alive = true;
		toast = new Toast(ctx.overlay);
		merchant = new Merchant(ctx, native, notify);
		ctx.overlay.addEventListener(Event.ENTER_FRAME, frame);
	}

	function notify(message:String, good:Bool):Void {
		ctx.log("message: " + message.split("\n").join(" / "));
		if (toast != null)
			toast.show(message, good);
	}

	function frame(_:Event):Void {
		if (!alive)
			return;
		try
			merchant.tick(inventoryState)
		catch (error:Dynamic)
			ErrorLog.report("Inventory Merchant frame failed", error);
		if (toast != null)
			try
				toast.tick(haxe.Timer.stamp(), false)
			catch (error:Dynamic)
				ErrorLog.report("Could not update the message", error);
	}

	override public function dispose():Void {
		alive = false;
		if (ctx != null && ctx.overlay != null)
			ctx.overlay.removeEventListener(Event.ENTER_FRAME, frame);
		for (s in coreSubs)
			if (s != null)
				s.cancel();
		coreSubs = [];
		if (merchant != null)
			merchant.dispose();
		merchant = null;
		if (toast != null)
			toast.dispose();
		toast = null;
		ErrorLog.reset();
	}
}
