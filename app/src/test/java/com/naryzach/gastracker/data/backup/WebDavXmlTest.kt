package com.naryzach.gastracker.data.backup

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WebDavXmlTest {

    private val listing = """<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/GasTracker/</D:href>
    <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat>
  </D:response>
  <D:response>
    <D:href>/GasTracker/gas-tracker-backup-2026-10-10-0930.json</D:href>
    <D:propstat><D:prop>
      <D:getcontentlength>14234</D:getcontentlength>
      <D:getlastmodified>Sat, 10 Oct 2026 16:30:05 GMT</D:getlastmodified>
      <D:resourcetype/>
    </D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat>
  </D:response>
  <D:response>
    <D:href>/GasTracker/My%20Notes.txt</D:href>
    <D:propstat><D:prop><D:getcontentlength>12</D:getcontentlength></D:prop></D:propstat>
  </D:response>
</D:multistatus>"""

    @Test
    fun `a listing is read into folders and files with sizes and dates`() {
        val entries = WebDavXml.parse(listing)
        assertEquals(3, entries.size)
        val folder = entries[0]
        assertTrue(folder.isFolder)
        val file = entries[1]
        assertFalse(file.isFolder)
        assertEquals("gas-tracker-backup-2026-10-10-0930.json", file.name)
        assertEquals(14234L, file.size)
        assertEquals(1_791_649_805_000L, file.modifiedMillis)
    }

    @Test
    fun `names are decoded from the address`() {
        assertEquals("My Notes.txt", WebDavXml.parse(listing)[2].name)
    }

    @Test
    fun `other prefixes and namespaces work too`() {
        val apache = """<?xml version="1.0"?><d:multistatus xmlns:d="DAV:"><d:response><d:href>/x/a.json</d:href><d:propstat><d:prop><d:getcontentlength>5</d:getcontentlength></d:prop></d:propstat></d:response></d:multistatus>"""
        val entries = WebDavXml.parse(apache)
        assertEquals("a.json", entries.single().name)
        assertNotNull(entries.single().size)
    }

    @Test
    fun `an empty folder lists just itself`() {
        val empty = """<D:multistatus xmlns:D="DAV:"><D:response><D:href>/GasTracker/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response></D:multistatus>"""
        assertTrue(WebDavXml.parse(empty).single().isFolder)
    }
}
