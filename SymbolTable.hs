module SymbolTable where

import qualified Data.Map as Map
import AST

-- Tipos da tabela de símbolos (AST) --

-- Informação semântica associada a cada identificar declarado
data SymbolInfo = SymbolInfo{
    symbolType :: Type
} deriving (Show, Eq)

-- Tabela de símbolos mapeando o nome da variável para a sua informação
type SymbolTable = Map.Map String SymbolInfo


--Operações fundamentais da tabela de símbolos --

--Inicializa uma tabela de símbolos vazia
emptyTable :: SymbolTable
emptyTable = Map.empty

--Inserire uma nova entrada na tabela (ou atualiza a informação caso o identificar já exista)
insertSymbol :: String -> SymbolInfo -> SymbolTable -> SymbolTable
insertSymbol ident info table =  Map.insert ident info table
                        
--Procura um identificador na tabela, devolvendo Just SymbolInfo ou Nothing
lookupSymbol :: String -> SymbolTable -> Maybe SymbolInfo
lookupSymbol ident table = Map.lookup ident table

--Insere uma lista de variáveis na tabela de símbolos de uma vez
insertBlock :: [(String, SymbolInfo)] -> SymbolTable -> SymbolTable
insertBlock [] table = table
insertBlock ((ident, info):xs) table = insertBlock xs (insertSymbol ident info table)
