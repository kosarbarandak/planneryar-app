import planner_access as pa, planner_account_bridge as b
from config import DATABASE_PATH
print(b.reconcile(pa.open_store("server_state", create=True), DATABASE_PATH))
