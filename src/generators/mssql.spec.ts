import * as mock from 'mock-fs';
import { EOL } from 'os';

import Config from '../common/config';
import { SqlIndex, SqlSequence, SqlTable } from '../queries/interfaces';
import MSSQLGenerator from './mssql';

describe('MSSQLGenerator', () => {
  let generator: MSSQLGenerator;

  beforeEach(() => {
    mock({
      [Config.defaultConfigFile]: JSON.stringify({ connections: [] }),
    });
    generator = new MSSQLGenerator(new Config());
    mock.restore();
  });

  afterAll(() => {
    mock.restore();
  });

  describe('table indexes', () => {
    const table: SqlTable = {
      object_id: 1,
      type: 'U',
      schema: 'dbo',
      name: 'T',
      identity_count: 0,
    } as SqlTable;

    const index = (overrides: Partial<SqlIndex>): SqlIndex => ({
      object_id: 1,
      index_id: 2,
      is_descending_key: false,
      is_included_column: false,
      is_unique: false,
      has_filter: false,
      filter_definition: null,
      name: 'IX_T',
      column: 'a',
      schema: 'dbo',
      table: 'T',
      type: 'NONCLUSTERED',
      ...overrides,
    });

    const script = (indexes: SqlIndex[]) =>
      generator.table(table, [], [], [], indexes);

    it('should keep the original format for a plain index', () => {
      const output = script([index({})]);

      expect(output).toContain(
        'CREATE NONCLUSTERED INDEX [IX_T] ON [dbo].[T]([a] ASC)' + EOL
      );
      expect(output).not.toContain('INCLUDE');
      expect(output).not.toContain(EOL + 'WHERE');
    });

    it('should script included columns separately from key columns', () => {
      const output = script([
        index({ column: 'a' }),
        index({ column: 'b', is_descending_key: true }),
        index({ column: 'c', is_included_column: true }),
        index({ column: 'd', is_included_column: true }),
      ]);

      expect(output).toContain(
        [
          'CREATE NONCLUSTERED INDEX [IX_T] ON [dbo].[T](',
          '    [a] ASC,',
          '    [b] DESC',
          ')',
          'INCLUDE ([c], [d])',
          '',
        ].join(EOL)
      );
    });

    it('should script the filter of a filtered index', () => {
      const filtered = {
        is_unique: true,
        has_filter: true,
        filter_definition: '([deleted_flag]=(0))',
      };
      const output = script([
        index({ ...filtered, column: 'a' }),
        index({ ...filtered, column: 'c', is_included_column: true }),
      ]);

      expect(output).toContain(
        [
          'CREATE UNIQUE NONCLUSTERED INDEX [IX_T] ON [dbo].[T]([a] ASC)',
          'INCLUDE ([c])',
          'WHERE ([deleted_flag]=(0))',
          '',
        ].join(EOL)
      );
    });
  });

  describe('filtered index without a visible definition', () => {
    it('should comment the whole index out', () => {
      const output = generator.table(
        { object_id: 1, type: 'U', schema: 'dbo', name: 'T' } as SqlTable,
        [],
        [],
        [],
        [
          {
            object_id: 1,
            index_id: 2,
            is_descending_key: false,
            is_included_column: false,
            is_unique: true,
            has_filter: true,
            filter_definition: null,
            name: 'IX_T',
            column: 'a',
            schema: 'dbo',
            table: 'T',
            type: 'NONCLUSTERED',
          },
        ]
      );

      expect(output).toContain(
        [
          '-- Filtered index: the filter definition is not visible to this login, so it is not scripted.',
          "-- IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('[dbo].[T]') AND name = 'IX_T')",
          '-- CREATE UNIQUE NONCLUSTERED INDEX [IX_T] ON [dbo].[T]([a] ASC)',
          '',
        ].join(EOL)
      );
      expect(output).not.toMatch(/^CREATE UNIQUE/m);
    });
  });

  describe('sequence', () => {
    const sequence = (overrides: Partial<SqlSequence>): SqlSequence => ({
      object_id: 1,
      schema: 'dbo',
      name: 'SEQ',
      system_type: 'int',
      precision: 10,
      scale: 0,
      start_value: '1',
      increment: '1',
      minimum_value: '1',
      maximum_value: '99999',
      is_cycling: true,
      is_cached: true,
      cache_size: null,
      ...overrides,
    });

    it('should script an idempotent CREATE SEQUENCE', () => {
      expect(generator.sequence(sequence({}))).toEqual(
        [
          "IF NOT EXISTS (SELECT 1 FROM sys.sequences WHERE object_id = OBJECT_ID('[dbo].[SEQ]'))",
          'CREATE SEQUENCE [dbo].[SEQ]',
          '    AS [int]',
          '    START WITH 1',
          '    INCREMENT BY 1',
          '    MINVALUE 1',
          '    MAXVALUE 99999',
          '    CYCLE',
          '    CACHE',
          '',
        ].join(EOL)
      );
    });

    it('should script precision, cache size and NO CYCLE', () => {
      const output = generator.sequence(
        sequence({
          system_type: 'decimal',
          precision: 18,
          scale: 0,
          is_cycling: false,
          cache_size: 50,
        })
      );

      expect(output).toContain('    AS [decimal](18, 0)' + EOL);
      expect(output).toContain('    NO CYCLE' + EOL);
      expect(output).toContain('    CACHE 50' + EOL);
    });

    it('should script NO CACHE', () => {
      const output = generator.sequence(sequence({ is_cached: false }));

      expect(output).toContain('    NO CACHE' + EOL);
    });
  });
});
