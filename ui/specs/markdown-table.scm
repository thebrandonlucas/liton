(test "Liton — a Markdown table in an agent's message shows as a table, aligned, its cells' Markdown drawn"
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 200 :body "{\"protocol\":1,\"daemon\":{\"id\":\"liton\",\"name\":\"liton\"},\"providers\":[{\"capabilities\":[{\"name\":\"chat\",\"version\":1}],\"id\":\"mock\",\"name\":\"Mock\"}],\"transformers\":[],\"topics\":[]}")
    (run-effect 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[{\"Sessions\":[{\"agent\":\"claude\",\"id\":\"s1\",\"provider\":\"mock\",\"status\":\"Idle\",\"title\":\"Fix tests\"}]}]}]}")
    (run-effect 2)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]},{\"capability\":\"chat.v1\",\"topic\":\"timeline/s1\",\"cursor\":\"1\",\"events\":[{\"Entry\":{\"event\":{\"AgentMessage\":{\"text\":\"Plans:\\n\\n| Plan | Price | Notes |\\n|:-----|------:|:-----:|\\n| **Pro** | $20 | `a|b` and \\\\| piped |\\n| [Team](https://example.org/team) | $1,200 | a row long enough to be wider than a phone, so the table scrolls inside the message | extra |\\n\\nAfter the table.\"}},\"sequence\":1}}]}]}")
    (run-effect 3)
    ; The header row, each column aligned as its delimiter says.
    (expect-visible (role columnheader :name "Plan"))
    (expect-attr (role columnheader :name "Plan") class "md-cell align-left")
    (expect-attr (role columnheader :name "Price") class "md-cell align-right")
    (expect-attr (role columnheader :name "Notes") class "md-cell align-center")
    (expect-attr (role cell :name "$20") class "md-cell align-right")
    ; Cells' Markdown is drawn, not shown as its source.
    (expect-visible (role cell :name "Pro"))
    (expect-visible (text "Pro"))
    (expect-absent (text "**Pro**") :never-drawn)
    (expect-attr (role link :name "Team") href "https://example.org/team")
    ; A pipe in code or escaped stays in its cell.
    (expect-visible (role cell :name "a|b and | piped"))
    ; A wide row is all there, a cell past the header's dropped.
    (expect-visible (role cell :name "a row long enough to be wider than a phone, so the table scrolls inside the message"))
    (expect-absent (text "extra") :never-drawn)
    (expect-visible (text "After the table."))
  )
)
