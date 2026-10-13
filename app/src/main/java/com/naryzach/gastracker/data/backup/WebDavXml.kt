package com.naryzach.gastracker.data.backup

import org.w3c.dom.Element
import org.xml.sax.InputSource
import java.io.StringReader
import java.net.URLDecoder
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import javax.xml.parsers.DocumentBuilderFactory

/** Reads the answer to a WebDAV directory listing (PROPFIND). Pure Java XML, so it is unit tested. */
object WebDavXml {
    data class Entry(val href: String, val isFolder: Boolean, val size: Long?, val modifiedMillis: Long?) {
        /** The last part of the address, decoded: the file or folder's own name. */
        val name: String get() = URLDecoder.decode(href.trimEnd('/').substringAfterLast('/').replace("+", "%2B"), "UTF-8")
    }

    fun parse(xml: String): List<Entry> {
        val factory = DocumentBuilderFactory.newInstance().apply {
            isNamespaceAware = true
            // The answer comes from the user's own server, but don't let it pull in anything external anyway.
            // (Not every XML parser supports every switch, so each one is optional.)
            for ((feature, value) in listOf(
                "http://apache.org/xml/features/disallow-doctype-decl" to true,
                "http://xml.org/sax/features/external-general-entities" to false,
                "http://xml.org/sax/features/external-parameter-entities" to false,
            )) runCatching { setFeature(feature, value) }
        }
        val doc = factory.newDocumentBuilder().parse(InputSource(StringReader(xml)))
        val responses = doc.getElementsByTagNameNS("DAV:", "response")
        return (0 until responses.length).mapNotNull { i ->
            val r = responses.item(i) as? Element ?: return@mapNotNull null
            fun text(tag: String): String? = r.getElementsByTagNameNS("DAV:", tag).item(0)?.textContent?.trim()?.ifEmpty { null }
            val href = text("href") ?: return@mapNotNull null
            Entry(
                href = href,
                isFolder = r.getElementsByTagNameNS("DAV:", "collection").length > 0,
                size = text("getcontentlength")?.toLongOrNull(),
                modifiedMillis = text("getlastmodified")?.let {
                    runCatching { ZonedDateTime.parse(it, DateTimeFormatter.RFC_1123_DATE_TIME).toInstant().toEpochMilli() }.getOrNull()
                },
            )
        }
    }
}
