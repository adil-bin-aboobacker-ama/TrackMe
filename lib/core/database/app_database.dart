import 'package:sqflite/sqflite.dart';

import '../constants/default_categories.dart';

/// Opens the database and runs migrations.
class AppDatabase {
  static const int schemaVersion = 3;
  static const String fileName = 'fintrack.db';

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? '${await dbFactory.getDatabasesPath()}/$fileName';
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: path != inMemoryDatabasePath,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => _migrate(db, 0, version),
        onUpgrade: _migrate,
      ),
    );
  }

  /// To change the schema, add a step here and raise [schemaVersion].
  static Future<void> _migrate(Database db, int from, int to) async {
    if (from < 1) await _createV1(db);
    // A written-off repayment closes a debt without any money moving.
    if (from < 2) {
      await db.execute(
        'ALTER TABLE transactions ADD COLUMN written_off INTEGER NOT NULL '
        'DEFAULT 0 CHECK (written_off IN (0,1))',
      );
    }
    if (from < 3) {
      await db.execute('''
        CREATE TABLE recurring (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          type TEXT NOT NULL CHECK (type IN ('expense','income')),
          amount INTEGER NOT NULL
            CHECK (typeof(amount) = 'integer' AND amount > 0),
          category_id INTEGER NOT NULL
            REFERENCES categories(id) ON DELETE RESTRICT,
          notes TEXT,
          day_of_month INTEGER NOT NULL CHECK (day_of_month BETWEEN 1 AND 31),
          next_due TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )''');
    }
  }

  static Future<void> _createV1(Database db) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        category_type TEXT NOT NULL CHECK (category_type IN ('expense','income')),
        is_default INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )''');

    for (final table in ['receivables', 'payables']) {
      batch.execute('''
        CREATE TABLE $table (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          person_name TEXT NOT NULL CHECK (length(trim(person_name)) > 0),
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted_at INTEGER
        )''');
    }

    batch.execute('''
      CREATE TABLE savings_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_name TEXT NOT NULL CHECK (length(trim(goal_name)) > 0),
        target_amount INTEGER NOT NULL CHECK (target_amount > 0),
        target_date TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER
      )''');

    // One ledger for every money movement. Loan balances and savings totals
    // are calculated from it, never stored separately.
    batch.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK (type IN (
          'expense','income','money_lent','money_borrowed',
          'receivable_repayment','payable_repayment',
          'savings_deposit','savings_withdrawal')),
        amount INTEGER NOT NULL
          CHECK (typeof(amount) = 'integer' AND amount > 0),
        entry_date TEXT NOT NULL,
        category_id INTEGER REFERENCES categories(id) ON DELETE RESTRICT,
        receivable_id INTEGER REFERENCES receivables(id) ON DELETE CASCADE,
        payable_id INTEGER REFERENCES payables(id) ON DELETE CASCADE,
        savings_goal_id INTEGER
          REFERENCES savings_goals(id) ON DELETE CASCADE,
        notes TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        CHECK ((category_id IS NOT NULL) = (type IN ('expense','income'))),
        CHECK ((receivable_id IS NOT NULL) =
          (type IN ('money_lent','receivable_repayment'))),
        CHECK ((payable_id IS NOT NULL) =
          (type IN ('money_borrowed','payable_repayment'))),
        CHECK ((savings_goal_id IS NOT NULL) =
          (type IN ('savings_deposit','savings_withdrawal')))
      )''');

    for (final column in [
      'entry_date',
      'category_id',
      'receivable_id',
      'payable_id',
      'savings_goal_id',
      'deleted_at',
    ]) {
      batch.execute('CREATE INDEX idx_tx_$column ON transactions($column)');
    }
    batch.execute(
      '''CREATE UNIQUE INDEX idx_one_lent ON transactions(receivable_id)
      WHERE type = 'money_lent' ''',
    );
    batch.execute(
      '''CREATE UNIQUE INDEX idx_one_borrowed ON transactions(payable_id)
      WHERE type = 'money_borrowed' ''',
    );

    batch.execute(
      'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    );
    batch.execute('''
      CREATE TABLE dashboard_settings (
        section TEXT PRIMARY KEY,
        position INTEGER NOT NULL,
        is_visible INTEGER NOT NULL DEFAULT 1
      )''');

    final now = DateTime.now().millisecondsSinceEpoch;
    void seed(List<String> names, String type) {
      for (final name in names) {
        batch.insert('categories', {
          'name': name,
          'category_type': type,
          'is_default': 1,
          'created_at': now,
          'updated_at': now,
        });
      }
    }

    seed(defaultExpenseCategories, 'expense');
    seed(defaultIncomeCategories, 'income');

    await batch.commit(noResult: true);
  }
}
