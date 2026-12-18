package app.stoep.imports

/** Minimal RFC 4180 reader for the open-data CSVs: quoted fields may hold commas and doubled quotes. */
object Csv {
    fun parseLine(line: String): List<String> {
        val fields = mutableListOf<String>()
        val field = StringBuilder()
        var quoted = false
        var i = 0
        while (i < line.length) {
            val c = line[i]
            when {
                quoted && c == '"' && line.getOrNull(i + 1) == '"' -> { field.append('"'); i++ }
                c == '"' -> quoted = !quoted
                c == ',' && !quoted -> { fields += field.toString(); field.clear() }
                else -> field.append(c)
            }
            i++
        }
        fields += field.toString()
        return fields
    }

    /** Rows as header → value maps. Quoted fields do not span lines in these files. */
    fun rows(lines: Sequence<String>): Sequence<Map<String, String>> {
        val iterator = lines.iterator()
        if (!iterator.hasNext()) return emptySequence()
        val header = parseLine(iterator.next().removePrefix("﻿"))
        return iterator.asSequence().filter { it.isNotBlank() }.map { line -> header.zip(parseLine(line)).toMap() }
    }
}
