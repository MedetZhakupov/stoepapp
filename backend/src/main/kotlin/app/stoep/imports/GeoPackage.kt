package app.stoep.imports

import java.nio.file.Path
import java.sql.DriverManager

/** Reads feature tables from a GeoPackage (SQLite) file. Geometries come back as plain WKB. */
object GeoPackage {
    /** Strips the GeoPackage binary header (magic `GP`, version, flags, SRS id, optional envelope) to leave WKB. */
    fun wkb(blob: ByteArray): ByteArray? {
        require(blob.size >= 8 && blob[0] == 'G'.code.toByte() && blob[1] == 'P'.code.toByte()) { "Not a GeoPackage geometry" }
        val flags = blob[3].toInt()
        if (flags and 0b0001_0000 != 0) return null // empty geometry
        val envelopeBytes = when ((flags shr 1) and 0b111) {
            0 -> 0
            1 -> 32
            2, 3 -> 48
            4 -> 64
            else -> throw IllegalArgumentException("Unknown GeoPackage envelope code")
        }
        return blob.copyOfRange(8 + envelopeBytes, blob.size)
    }

    /** Calls [row] for each feature of [table]: its attribute values for [columns] and its WKB geometry. */
    fun read(file: Path, table: String, columns: List<String>, row: (attributes: List<String?>, wkb: ByteArray) -> Unit) {
        require(table.all { it.isLetterOrDigit() || it == ' ' || it == '_' }) { "Unsafe table name" }
        require(columns.all { c -> c.all { it.isLetterOrDigit() || it == '_' } }) { "Unsafe column name" }
        DriverManager.getConnection("jdbc:sqlite:$file").use { connection ->
            val geometryColumn = connection.createStatement().use { statement ->
                statement.executeQuery("SELECT column_name FROM gpkg_geometry_columns WHERE table_name = '$table'").use {
                    check(it.next()) { "No geometry column for $table" }
                    it.getString(1)
                }
            }
            val select = "SELECT ${columns.joinToString { "\"$it\"" }}, \"$geometryColumn\" FROM \"$table\""
            connection.createStatement().use { statement ->
                statement.executeQuery(select).use { rows ->
                    while (rows.next()) {
                        val geometry = rows.getBytes(columns.size + 1)?.let(::wkb) ?: continue
                        row(columns.indices.map { rows.getString(it + 1) }, geometry)
                    }
                }
            }
        }
    }
}
