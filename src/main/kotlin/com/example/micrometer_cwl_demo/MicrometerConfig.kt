package com.example.micrometer_cwl_demo

import io.micrometer.core.instrument.config.MeterFilter
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration

@Configuration
class MicrometerConfig {

    @Bean
    fun meterFilter(): MeterFilter {
        val allowedMetrics = setOf(
            // JVM GC
            "jvm.gc.pause",
            "jvm.gc.overhead",
            "jvm.gc.live.data.size",
            "jvm.gc.max.data.size",
            // JVM Memory
            "jvm.memory.used",
            "jvm.memory.max",
            // JVM Threads
            "jvm.threads.live",
            "jvm.threads.daemon",
            "jvm.threads.peak",
            // HikariCP connection pool
            "hikaricp.connections.active",
            "hikaricp.connections.pending",
            "hikaricp.connections.timeout",
            "hikaricp.connections.max",
        )
        return MeterFilter.denyUnless { id ->
            allowedMetrics.any { prefix -> id.name.startsWith(prefix) }
        }
    }
}
