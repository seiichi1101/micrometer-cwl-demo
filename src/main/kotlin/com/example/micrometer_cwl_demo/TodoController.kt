package com.example.micrometer_cwl_demo

import org.springframework.data.repository.findByIdOrNull
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.*

data class TodoRequest(val title: String)

@RestController
@RequestMapping("/todos")
class TodoController(
    private val repo: TodoRepository,
) {
    @GetMapping
    fun list(): List<Todo> = repo.findAll()

    @GetMapping("/{id}")
    fun get(@PathVariable id: Long): ResponseEntity<Todo> =
        repo.findByIdOrNull(id)
            ?.let { ResponseEntity.ok(it) }
            ?: ResponseEntity.notFound().build()

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    fun create(@RequestBody req: TodoRequest): Todo {
        val todo = repo.save(Todo(title = req.title))
        return todo
    }

    @PatchMapping("/{id}/complete")
    fun complete(@PathVariable id: Long): ResponseEntity<Todo> {
        val todo = repo.findByIdOrNull(id) ?: return ResponseEntity.notFound().build()
        if (!todo.completed) {
            todo.completed = true
            repo.save(todo)
        }
        return ResponseEntity.ok(todo)
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    fun delete(@PathVariable id: Long): ResponseEntity<Void> {
        if (!repo.existsById(id)) return ResponseEntity.notFound().build()
        repo.deleteById(id)
        return ResponseEntity.noContent().build()
    }
}
