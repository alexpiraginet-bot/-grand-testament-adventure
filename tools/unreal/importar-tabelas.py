# Runs inside the editor, after the module has been built with Tabelas.h. Brings what tabelas.mjs wrote into /Game/GTA/Dados, one data table for each file.
# GTA_TABELAS is the folder of tabelas.mjs. NOT YET RUN in the editor: written beside Tabelas.h, checked for syntax only.
import json
import os

import unreal

PASTA, DESTINO = os.path.abspath(os.environ['GTA_TABELAS']), '/Game/GTA/Dados'
falhas = []
for arquivo in sorted(f for f in os.listdir(PASTA) if f.startswith('DT_') and f.endswith('.json')):
    nome, caminho = arquivo[:-5], os.path.join(PASTA, arquivo)
    with open(caminho, encoding='utf-8') as f:
        linhas = len(json.load(f))
    estrutura = unreal.load_object(None, '/Script/GrandTestament.Linha' + nome[3:])
    if not estrutura:
        falhas.append(nome + ': falta a estrutura em Tabelas.h')
        continue
    tabela = unreal.load_asset(DESTINO + '/' + nome)
    if not tabela:
        fabrica = unreal.DataTableFactory()
        fabrica.set_editor_property('struct', estrutura)
        tabela = unreal.AssetToolsHelpers.get_asset_tools().create_asset(nome, DESTINO, unreal.DataTable, fabrica)
    certo = unreal.DataTableFunctionLibrary.fill_data_table_from_json_file(tabela, caminho)
    ha = len(unreal.DataTableFunctionLibrary.get_data_table_row_names(tabela))
    if not certo or ha != linhas:
        falhas.append('%s: %d linhas de %d' % (nome, ha, linhas))
        continue
    unreal.EditorAssetLibrary.save_loaded_asset(tabela)
    unreal.log('Tabela %s: %d linhas' % (nome, ha))
if falhas:
    raise RuntimeError('TABELAS REPROVADAS: ' + '; '.join(falhas))
