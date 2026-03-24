package com.example.micrometer_cwl_demo

import jakarta.persistence.*

@Entity
@Table(name = "todos")
class Todo(
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    val id: Long = 0,

    var title: String,

    var completed: Boolean = false,
)
