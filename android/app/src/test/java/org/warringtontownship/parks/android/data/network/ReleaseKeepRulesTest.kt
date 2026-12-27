package org.warringtontownship.parks.android.data.network

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.lang.reflect.Modifier
import java.lang.reflect.ParameterizedType
import java.lang.reflect.Type
import java.lang.reflect.WildcardType

/**
 * Release builds strip any field or constructor that only Gson uses, unless
 * proguard-rules.pro keeps it. Unit tests run unstripped, so check the rules here.
 */
class ReleaseKeepRulesTest {

    @Test
    fun `every type the app downloads is kept in release builds`() {
        val downloaded = mutableSetOf<Class<*>>()
        listOf(TrailsApiService::class.java, HuntApiService::class.java, ApiVersionsService::class.java)
            .flatMap { it.declaredMethods.toList() }
            // A suspend function's result is the type argument of its last parameter.
            .forEach { collect(it.genericParameterTypes.last(), downloaded) }
        assertTrue(ApiVersions::class.java in downloaded)

        val rules = File("proguard-rules.pro").readLines()
        val missing = downloaded.map { it.name }.filterNot { name ->
            rules.any { it.startsWith("-keep") && it.contains("class $name { <fields>; <init>(...); }") }
        }
        assertEquals(emptyList<String>(), missing)
    }

    private fun collect(type: Type, found: MutableSet<Class<*>>) {
        when (type) {
            is ParameterizedType -> type.actualTypeArguments.forEach { collect(it, found) }
            is WildcardType -> (type.lowerBounds + type.upperBounds).forEach { collect(it, found) }
            is Class<*> -> if (type.name.startsWith("org.warringtontownship.") && found.add(type)) {
                type.declaredFields
                    .filterNot { Modifier.isStatic(it.modifiers) }
                    .forEach { collect(it.genericType, found) }
            }
        }
    }
}
