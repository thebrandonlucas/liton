(test "Liton — once the daemon serves another liton than the page runs, the page says so and offers Reload to update, which reloads it"
  (steps
    (stub-http "manifest" :url "/liton/v1/manifest" :status 200 :body "{\"protocol\":1,\"daemon\":{\"id\":\"liton\",\"name\":\"liton\"},\"providers\":[{\"capabilities\":[{\"name\":\"chat\",\"version\":1},{\"name\":\"tickets\",\"version\":1}],\"id\":\"tickets\",\"name\":\"Tickets\"}],\"transformers\":[],\"topics\":[],\"version\":{\"version\":\"0.3.0\",\"commit\":\"4250da7\"}}")
    (run-effect 1)
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]}],\"version\":{\"version\":\"0.3.0\",\"commit\":\"4250da7\"}}")
    (run-effect 2)
    (expect-absent (text "A new version of liton is available."))
    (stub-http "poll" :url "/liton/v1/poll" :status 200 :body "{\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"cursor\":\"c1\",\"events\":[]}],\"version\":{\"version\":\"0.3.0\",\"commit\":\"9f1e2d3\"}}")
    (run-effect 3)
    (expect-visible (text "A new version of liton is available."))
    (click (role button :name "Reload to update"))
    (expect-port-sent "liton/reload" 1 "{}")
  )
)
