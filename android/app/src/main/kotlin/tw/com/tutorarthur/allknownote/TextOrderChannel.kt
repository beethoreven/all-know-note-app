package tw.com.tutorarthur.allknownote

import android.icu.text.Collator
import android.icu.util.ULocale
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Orders texts as a phone set to Traditional Chinese (Taiwan) does: by strokes. */
class TextOrderChannel {
    private val collator by lazy { Collator.getInstance(ULocale("zh_Hant_TW@collation=stroke")) }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "tw.com.tutorarthur.allknownote/text_order").setMethodCallHandler { call, result ->
            if (call.method != "order") return@setMethodCallHandler result.notImplemented()
            try {
                val keys = (call.arguments as List<*>).map { collator.getCollationKey(it as String) }
                result.success(keys.indices.sortedWith { a, b -> keys[a].compareTo(keys[b]) })
            } catch (e: Throwable) {
                result.error("order_failed", e.javaClass.simpleName, null)
            }
        }
    }
}
