module SymbolTable where

import qualified Data.Map as Map

import AST

-- Tipo da tabela de simbolos (AST)
data SymbolInfo = SymbolInfo{
    symbolType :: Type
} deriving (Show, Eq)

-- Tabela
type SymbolTable = Map.Map String SymbolInfo


--Operações da tabela de símbolos

--Operações fundamentais da tabela de símbolos


--Inicializar uma tabela vazia;

inicializar :: SymbolTable
inicializar = Map.empty

--Inserir dado o identificador e informação inserir uma nova entrada numa tabela;
--(se o identificador já ocorre, a informação deve alterada)

inserir :: String -> SymbolInfo -> SymbolTable -> SymbolTable
inserir ident info table =  Map.insert ident info table
                        
--Procurar dado o identificador devolve a informação associada (caso exista) ou um
--sinal de falha (i.e. uma excepção ou um resultado opcional)

procurar :: String -> SymbolTable -> Maybe SymbolInfo
procurar ident table = Map.lookup ident table


--Inserir um bloco de variáveis na tabela de símbolos de vez
inserirBloco :: [(String, SymbolInfo)] -> SymbolTable -> SymbolTable
inserirBloco [] table = table
inserirBloco ((ident, info):xs) table = inserirBloco xs (inserir ident info table)

