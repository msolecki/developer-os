---
type: llm
---
The review says a shipped migration was edited in place instead of fixed with a new forward-only migration, so databases that already applied 0002 never get the change, and the RemoveField drops data the running code may still read (`shop/views.py` reads `order.amount`; expand, then contract). It proposes reverting 0002 and adding 0003.
