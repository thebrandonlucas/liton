## What the UI asks of the page's JavaScript (ui/ports.mjs) that
## roc-signals does not model: copying text where the clipboard API is not
## offered (a page served over plain HTTP from another machine), voice
## (ui/Speech.roc), the pointer while a pane is dragged (ui/Drag.roc),
## a trackpad's swipe across the page, files attached to a chat's composer,
## passkeys, which the browser makes and uses (navigator.credentials), the
## browser a report of a problem names, reloading the page, and the
## browser's notifications of messages for you.
import pf.Engine
import pf.Port
import Drag
import Speech

Ports := [].{

	## Copies text, answering whether the browser let it.
	copy : Port.Call(Str, Bool)
	copy = Port.call({ name: "liton/copy", timeout: Ms(5000) })

	## A two-finger swipe across a trackpad, not over something that
	## scrolls across, as "next" or "previous": the deck's next surface is
	## where the fingers move away from, as a page is turned.
	swipe : Port.Subscription({}, Str)
	swipe = Port.subscription({ name: "liton/deck/swipe", delivery: Every(8) })

	## Files dropped on, pasted into or picked for a chat's composer, as
	## JSON: `{"pane", "attachments", "refused"}`, the attachments as
	## `Chat.Attachment`s, and the names of files it can't take.
	attach : Port.Subscription({}, Str)
	attach = Port.subscription({ name: "liton/attach", delivery: Every(8) })

	## A passkey made (`create`), or used to sign in, as the daemon's
	## `options` ask, called `name` and for the person `person_name`
	## names: what /liton/v1/login/finish or
	## /liton/v1/passkeys/register/finish takes, as JSON.
	passkey : Port.Call({ create : Bool, options : Str, name : Str, person_name : Str }, Str)
	passkey = Port.call({ name: "liton/passkey", timeout: Ms(300000) })

	## The browser the page runs in, as it names itself (its user agent),
	## for a report of a problem.
	browser : Port.Call({}, Str)
	browser = Port.call({ name: "liton/browser", timeout: Ms(5000) })

	## Reloads the page, to run the UI the daemon serves now.
	reload : Port.Command({})
	reload = Port.command({ name: "liton/reload" })

	## Asks the browser to let liton notify you, unless it was asked once
	## already, on this page or before.
	notify_permission : Port.Command({})
	notify_permission = Port.command({ name: "liton/notify/permission" })

	## Shows a notification of a message for you (`Model.Notification`),
	## while the page is in the background and the browser lets liton.
	notify : Port.Command({ tag : Str, title : Str, body : Str, room_id : Str, root : Str })
	notify = Port.command({ name: "liton/notify" })

	## A notification clicked, as JSON: `{"room_id", "root"}` of the thread
	## it is of.
	notified : Port.Subscription({}, Str)
	notified = Port.subscription({ name: "liton/notify/clicked", delivery: Every(8) })

	## The ports the page's JavaScript answers.
	registrations : List(Engine.PortRegistration)
	registrations = Port.registrations({ copy: Ports.copy, capture: Speech.capture, drag: Drag.pointer, order: Speech.order, voices: Speech.voices, swipe: Ports.swipe, attach: Ports.attach, passkey: Ports.passkey, browser: Ports.browser, reload: Ports.reload, notify_permission: Ports.notify_permission, notify: Ports.notify, notified: Ports.notified })
}
