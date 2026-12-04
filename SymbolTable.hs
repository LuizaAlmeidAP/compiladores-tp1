module SymbolTable where

import qualified Data.Map as Map

import AST

-- Tipo da tabela de simbolos (AST)
data SymbolInfo = SymbolInfo{
    symbolType :: Type
} deriving (Show, Eq)

-- Tabela de símbolos
type SymbolTable = Map.Map String SymbolInfo


--Operações da tabela de símbolos

--Operações fundamentais da tabela de símbolos


--Inicializar uma tabela vazia;

emptyTable :: SymbolTable
emptyTable = Map.empty

--Inserir dado o identificador e informação inserir uma nova entrada numa tabela;
--(se o identificador já ocorre, a informação deve alterada)

insertSymbol :: String -> SymbolInfo -> SymbolTable -> SymbolTable
insertSymbol ident info table =  Map.insert ident info table
                        
--Procurar dado o identificador devolve a informação associada (caso exista) ou um
--sinal de falha (i.e. uma excepção ou um resultado opcional)

lookupSymbol :: String -> SymbolTable -> Maybe SymbolInfo
lookupSymbol ident table = Map.lookup ident table


--Inserir um bloco de variáveis na tabela de símbolos de vez
insertBlock :: [(String, SymbolInfo)] -> SymbolTable -> SymbolTable
insertBlock [] table = table
insertBlock ((ident, info):xs) table = insertBlock xs (insertSymbol ident info table)
