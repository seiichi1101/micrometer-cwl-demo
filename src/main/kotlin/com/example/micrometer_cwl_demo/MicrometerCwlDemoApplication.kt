package com.example.micrometer_cwl_demo

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication

@SpringBootApplication
class MicrometerCwlDemoApplication

fun main(args: Array<String>) {
	runApplication<MicrometerCwlDemoApplication>(*args)
}
