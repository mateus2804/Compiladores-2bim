/*
    TRABALHO DE COMPILADORES - PARTE 3
    Implementação de:
    - Tabela de Símbolos
    - Árvore Sintática
    - Análise Semântica
    - Geração de Código Intermediário (Three Address Code)
*/

%{
    // ========== VARIÁVEIS GLOBAIS ==========
    var escopoAtual = 0;
    var contadorEscopo = 0;
    var pilhaEscopos = [0]; 
    var tabelaSimbolos = [];
    var dentroFuncao = false; 
    var blocoGlobalDetectado = false; 

    // Contadores para gerar identificadores únicos
    var nInt = 0;
    var nFloat = 0;
    var nChar = 0;
    var nDouble = 0;
    var tempCounter = 0; 

    var arvoresSintaticas = []; 
    var codigoIntermediario = []; 
    var errosSemanticos = []; 

    // Identificadores conhecidos (macros padrão e definidas pelo usuário)
    var identificadoresConhecidos = ['NULL', 'EOF', 'stdin', 'stdout', 'stderr'];

    // Variável temporária para armazenar parâmetros de função
    var parametrosFuncaoAtual = [];

    // ========== FUNÇÃO DE RESET ==========
    function resetarEstado() {
        escopoAtual = 0;
        contadorEscopo = 0;
        pilhaEscopos = [0];
        tabelaSimbolos = [];
        dentroFuncao = false;
        blocoGlobalDetectado = false;
        nInt = 0;
        nFloat = 0;
        nChar = 0;
        nDouble = 0;
        tempCounter = 0;
        arvoresSintaticas = [];
        codigoIntermediario = [];
        errosSemanticos = [];
        identificadoresConhecidos = ['NULL', 'EOF', 'stdin', 'stdout', 'stderr'];
        parametrosFuncaoAtual = [];
    }

    // Expõe a função para ser chamada externamente
    if (typeof parser !== 'undefined' && parser.yy) {
        parser.yy.resetarEstado = resetarEstado;
    }

    // ========== FUNÇÕES DA TABELA DE SÍMBOLOS ==========

    function criarSimbolo(tipo, nome, escopo) {
        // Verifica se já existe no escopo atual
        var existe = tabelaSimbolos.find(function(s) {
            return s.nome === nome && s.escopo === escopo;
        });

        if (existe) {
            errosSemanticos.push('ERRO: Variável "' + nome + '" já declarada no escopo ' + escopo);
            return existe;
        }

        var prefixo = 'i';
        var contador = nInt++;
        if (tipo.indexOf('float') >= 0) {
            prefixo = 'f';
            contador = nFloat++;
        } else if (tipo.indexOf('char') >= 0) {
            prefixo = 'c';
            contador = nChar++;
        } else if (tipo.indexOf('double') >= 0) {
            prefixo = 'd';
            contador = nDouble++;
        } else if (tipo.indexOf('int') >= 0) {
            contador = nInt++;
        }

        var id = '@' + prefixo + contador;

        var simbolo = {
            id: id,
            nome: nome,
            tipo: tipo,
            escopo: escopo
        };

        tabelaSimbolos.push(simbolo);
        return simbolo;
    }

    function buscarSimbolo(nome, escopo) {
        if (identificadoresConhecidos.indexOf(nome) !== -1) {
            return { nome: nome, tipo: 'known_identifier', escopo: -1 };
        }
        for (var i = pilhaEscopos.length - 1; i >= 0; i--) {
            var escopoAtual = pilhaEscopos[i];
            for (var j = tabelaSimbolos.length - 1; j >= 0; j--) {
                if (tabelaSimbolos[j].nome === nome && tabelaSimbolos[j].escopo === escopoAtual) {
                    return tabelaSimbolos[j];
                }
            }
        }
        return null;
    }

    function entrarEscopo() {
        contadorEscopo++;
        escopoAtual = contadorEscopo;
        pilhaEscopos.push(escopoAtual);
    }

    function sairEscopo() {
        pilhaEscopos.pop();
        escopoAtual = pilhaEscopos[pilhaEscopos.length - 1];
    }

    // ========== FUNÇÕES DA ÁRVORE SINTÁTICA ==========

    function criarNo(tipo, valor, esquerda, direita) {
        return {
            tipo: tipo,
            valor: valor,
            esquerda: esquerda || null,
            direita: direita || null
        };
    }

    function imprimirArvore(no, prefixo) {
        prefixo = prefixo || '';
        if (!no) return '';

        var resultado = '';
        if (no.tipo === 'ATT') {
            resultado += prefixo + 'ATT (=)\n';
            resultado += imprimirArvore(no.esquerda, prefixo + '  ├─');
            resultado += imprimirArvore(no.direita, prefixo + '  └─');
        } else if (no.tipo === 'OP') {
            resultado += prefixo + 'OP (' + no.valor + ')\n';
            resultado += imprimirArvore(no.esquerda, prefixo + '  ├─');
            resultado += imprimirArvore(no.direita, prefixo + '  └─');
        } else if (no.tipo === 'VAR') {
            resultado += prefixo + 'VAR: ' + no.valor + '\n';
        } else if (no.tipo === 'INT' || no.tipo === 'FLOAT') {
            resultado += prefixo + no.tipo + ': ' + no.valor + '\n';
        } else {
            resultado += prefixo + no.valor + '\n';
        }

        return resultado;
    }

    function imprimirArvoreInOrder(no) {
        if (!no) return '';
        var resultado = '';
        resultado += imprimirArvoreInOrder(no.esquerda);
        resultado += no.valor + ' ';
        resultado += imprimirArvoreInOrder(no.direita);
        return resultado;
    }

    // ========== FUNÇÕES DE CÓDIGO INTERMEDIÁRIO ==========

    function gerarTemp() {
        return 't' + (tempCounter++);
    }

    function gerarCodigoIntermediario(no) {
        if (!no) return null;

        if (no.tipo === 'INT' || no.tipo === 'FLOAT' || no.tipo === 'VAR') {
            return no.valor;
        }

        var esq = gerarCodigoIntermediario(no.esquerda);
        var dir = gerarCodigoIntermediario(no.direita);

        if (no.tipo === 'ATT') {
            // Atribuição: var = expr
            var codigo = esq + ' = ' + dir;
            codigoIntermediario.push(codigo);
            return esq;
        } else if (no.tipo === 'OP') {
            // Operação aritmética: temp = op1 operador op2
            var temp = gerarTemp();
            var operador = no.valor;
            var codigo = temp + ' = ' + esq + ' ' + operador + ' ' + dir;
            codigoIntermediario.push(codigo);
            return temp;
        }

        return null;
    }

    // ========== FUNÇÕES DE ANÁLISE SEMÂNTICA ==========

    function verificarTipoVariavel(nome) {
        var simbolo = buscarSimbolo(nome, escopoAtual);
        if (!simbolo) {
            errosSemanticos.push('ERRO SEMÂNTICO: Variável "' + nome + '" não declarada ou fora do escopo');
            return null;
        }
        return simbolo.tipo;
    }

    function obterTipoExpressao(no) {
        if (!no) return null;

        if (no.tipo === 'INT') {
            return 'int';
        } else if (no.tipo === 'FLOAT') {
            return 'float';
        } else if (no.tipo === 'CHAR') {
            return 'char';
        } else if (no.tipo === 'VAR') {
            return verificarTipoVariavel(no.valor);
        } else if (no.tipo === 'OP') {
            // Para operações, verifica os tipos dos operandos
            var tipoEsq = obterTipoExpressao(no.esquerda);
            var tipoDir = obterTipoExpressao(no.direita);

            if (!tipoEsq || !tipoDir) {
                return null;
            }

            // Se um dos operandos é float, o resultado é float
            if (tipoEsq === 'float' || tipoDir === 'float') {
                return 'float';
            }

            // Se ambos são int, resultado é int
            if (tipoEsq === 'int' && tipoDir === 'int') {
                return 'int';
            }

            // Tipos incompatíveis
            errosSemanticos.push('ERRO SEMÂNTICO: Operação ' + no.valor +
                                ' com tipos incompatíveis: "' + tipoEsq + '" e "' + tipoDir + '"');
            return null;
        }

        return null;
    }

    function verificarCompatibilidadeTipos(tipoVar, tipoExpr, nomeVar) {
        // Normaliza os tipos
        var t1 = tipoVar ? tipoVar.replace(/\s+/g, ' ').trim() : '';
        var t2 = tipoExpr ? tipoExpr.replace(/\s+/g, ' ').trim() : '';

        if (!t2) {
            // Tipo da expressão não pôde ser determinado (já foi reportado erro)
            return false;
        }

        if (t1 !== t2) {
            errosSemanticos.push('ERRO SEMÂNTICO: Atribuição de tipo incompatível à variável "' +
                                nomeVar + '": esperado "' + t1 + '", recebido "' + t2 + '"');
            return false;
        }

        return true;
    }

    // ========== FUNÇÕES DE IMPRESSÃO ==========

    function imprimirTabelaSimbolos() {
        console.log('\n' + '='.repeat(60));
        console.log('TABELA DE SÍMBOLOS');
        console.log('='.repeat(60));
        console.log('ID       | Nome          | Tipo          | Escopo');
        console.log('-'.repeat(60));
        for (var i = 0; i < tabelaSimbolos.length; i++) {
            var s = tabelaSimbolos[i];
            var id = (s.id + '        ').substring(0, 9);
            var nome = (s.nome + '              ').substring(0, 14);
            var tipo = (s.tipo + '              ').substring(0, 14);
            console.log(id + '| ' + nome + '| ' + tipo + '| ' + s.escopo);
        }
        console.log('='.repeat(60) + '\n');
    }

    function imprimirArvoresSintaticas() {
        if (arvoresSintaticas.length > 0) {
            console.log('\n' + '='.repeat(60));
            console.log('ÁRVORES SINTÁTICAS');
            console.log('='.repeat(60));
            for (var i = 0; i < arvoresSintaticas.length; i++) {
                console.log('\nÁrvore ' + (i + 1) + ':');
                console.log(imprimirArvore(arvoresSintaticas[i], ''));
                console.log('Notação in-order: ' + imprimirArvoreInOrder(arvoresSintaticas[i]));
            }
            console.log('='.repeat(60) + '\n');
        }
    }

    function imprimirCodigoIntermediario() {
        if (codigoIntermediario.length > 0) {
            console.log('\n' + '='.repeat(60));
            console.log('CÓDIGO INTERMEDIÁRIO (Three Address Code)');
            console.log('='.repeat(60));
            for (var i = 0; i < codigoIntermediario.length; i++) {
                console.log((i + 1) + ': ' + codigoIntermediario[i]);
            }
            console.log('='.repeat(60) + '\n');
        }
    }

    function imprimirErrosSemanticos() {
        if (errosSemanticos.length > 0) {
            console.log('\n' + '='.repeat(60));
            console.log('ERROS SEMÂNTICOS');
            console.log('='.repeat(60));
            for (var i = 0; i < errosSemanticos.length; i++) {
                console.log((i + 1) + '. ' + errosSemanticos[i]);
            }
            console.log('='.repeat(60) + '\n');
        } else {
            console.log('\n✓ Nenhum erro semântico encontrado\n');
        }
    }

    function extrairNomeVariavel(declarador) {
        // Se for um objeto, pega a propriedade 'nome'
        if (typeof declarador === 'object' && declarador !== null) {
            return declarador.nome || '';
        }
        // Se for string, processa normalmente
        if (typeof declarador === 'string') {
            var nome = declarador.replace(/[\*\[\]=0-9\s\{\}]/g, '');
            nome = nome.split(/[^a-zA-Z0-9_]/)[0];
            return nome;
        }
        return '';
    }
%}

%lex
%%

/* Ignorar espaços em branco e comentários */
\s+                   /* ignorar */
"//".*                /* ignorar */
"/*"[.|\n]*?"*/"       /* ignorar */

/* Pré-processador */
"#include"            return 'INCLUDE'
"#define"             return 'DEFINE'

/* Palavras Reservadas */
"auto"                return 'AUTO'
"break"               return 'BREAK'
"case"                return 'CASE'
"char"                return 'CHAR'
"const"               return 'CONST'
"continue"            return 'CONTINUE'
"default"             return 'DEFAULT'
"do"                  return 'DO'
"double"              return 'DOUBLE'
"else"                return 'ELSE'
"enum"                return 'ENUM'
"extern"              return 'EXTERN'
"float"               return 'FLOAT'
"for"                 return 'FOR'
"goto"                return 'GOTO'
"if"                  return 'IF'
"int"                 return 'INT'
"long"                return 'LONG'
"register"            return 'REGISTER'
"return"              return 'RETURN'
"short"               return 'SHORT'
"signed"              return 'SIGNED'
"sizeof"              return 'SIZEOF'
"static"              return 'STATIC'
"struct"              return 'STRUCT'
"switch"              return 'SWITCH'
"typedef"             return 'TYPEDEF'
"union"               return 'UNION'
"unsigned"            return 'UNSIGNED'
"void"                return 'VOID'
"volatile"            return 'VOLATILE'
"while"               return 'WHILE'

/* Números (float primeiro para evitar ambiguidade) */
[0-9]+\.[0-9]+        return 'FLOAT_NUMBER'
[0-9]+                return 'INT_NUMBER'

/* Literais */
\"(\\.|[^"\\])*\"      return 'STRING_LITERAL'
\'(\\.|[^'\\])\'        return 'CHAR_LITERAL'

/* Identificadores */
[a-zA-Z_][a-zA-Z0-9_]* return 'IDENTIFIER'

/* Operadores e Símbolos */
"&&"                  return 'AND_OP'
"||"                  return 'OR_OP'
"<<="                 return 'LSHIFT_ASSIGN'
">>="                 return 'RSHIFT_ASSIGN'
"=="                  return 'EQ_OP'
"!="                  return 'NE_OP'
"<="                  return 'LE_OP'
">="                  return 'GE_OP'
"++"                  return 'INC_OP'
"--"                  return 'DEC_OP'
"+="                  return 'ADD_ASSIGN'
"-="                  return 'SUB_ASSIGN'
"*="                  return 'MUL_ASSIGN'
"/="                  return 'DIV_ASSIGN'
"%="                  return 'MOD_ASSIGN'
"|="                  return 'OR_ASSIGN'
"&="                  return 'AND_ASSIGN'
"^="                  return 'XOR_ASSIGN'
"->"                  return 'ARROW'
"&"                   return '&'
"|"                   return '|'
"^"                   return '^'
"~"                   return '~'
"!"                   return '!'
"?"                   return '?'
":"                   return ':'
"+"                   return '+'
"-"                   return '-'
"*"                   return '*'
"/"                   return '/'
"%"                   return '%'
"="                   return '='
"<<"                  return 'LSHIFT'
">>"                  return 'RSHIFT'
"<"                   return '<'
">"                   return '>'
";"                   return ';'
","                   return ','
"."                   return '.'
"["                   return '['
"]"                   return ']'
"{"                   return '{'
"}"                   return '}'
"("                   return '('
")"                   return ')'

<<EOF>>               return 'EOF'
.                     return 'INVALID'

/lex

%start program
%right '=' ADD_ASSIGN SUB_ASSIGN MUL_ASSIGN DIV_ASSIGN
%left OR_OP
%left AND_OP
%left EQ_OP NE_OP
%left '<' '>' LE_OP GE_OP LSHIFT RSHIFT
%left '+' '-'
%left '*' '/' '%'
%right UMINUS

%%

program
    : top_level_statement_list EOF
        {
            console.log("\n✓ Análise Sintática finalizada com sucesso!");
            imprimirTabelaSimbolos();
            imprimirArvoresSintaticas();
            imprimirCodigoIntermediario();
            imprimirErrosSemanticos();
            return $1;
        }
    ;

top_level_statement_list
    : /* empty */ { $$ = []; }
    | top_level_statement_list top_level_statement { $1.push($2); $$ = $1; }
    ;

top_level_statement
    : preprocessor_directive
        { $$ = $1; }
    | declaration
        { $$ = $1; }
    | function_definition
        { $$ = $1; }
    | statement
        { $$ = $1; }
    ;

statement_list
    : /* empty */ { $$ = []; }
    | statement_list statement { $1.push($2); $$ = $1; }
    ;

statement
    : expression_statement
        { $$ = $1; }
    | declaration
        { $$ = $1; }
    | selection_statement
        { $$ = $1; }
    | iteration_statement
        { $$ = $1; }
    | jump_statement
        { $$ = $1; }
    | block_statement
        { $$ = $1; }
    | labeled_statement
        { $$ = $1; }
    ;

preprocessor_directive
    : INCLUDE '<' IDENTIFIER '.' IDENTIFIER '>'
        { $$ = '#include <' + $3 + '.' + $5 + '>'; }
    | INCLUDE '<' IDENTIFIER '>'
        { $$ = '#include <' + $3 + '>'; }
    | DEFINE IDENTIFIER any_number
        {
            // Adiciona a macro à lista de identificadores conhecidos
            identificadoresConhecidos.push($2);
            console.log("[Pré-processador] Macro definida: " + $2 + " = " + $3);
            $$ = '#define ' + $2 + ' ' + $3;
        }
    ;

declaration
    : type_specifier declarator_list ';'
        {
            var tipo = $1;
            var declaradores = $2;
            for (var i = 0; i < declaradores.length; i++) {
                var nome = extrairNomeVariavel(declaradores[i]);
                if (nome) {
                    criarSimbolo(tipo, nome, escopoAtual);
                    console.log("[Tabela de Símbolos] Declaração: " + tipo + " " + nome + " (escopo " + escopoAtual + ")");
                }
            }
            $$ = { type: 'DECLARATION', typeSpec: $1, declarators: $2 };
        }
    | type_specifier ';'
        {
            console.log("[Tabela de Símbolos] Declaração de tipo: " + $1);
            $$ = { type: 'TYPE_DECL', typeSpec: $1 };
        }
    | TYPEDEF type_specifier declarator_list ';'
        {
            var tipo = $2;
            var declaradores = $3;
            for (var i = 0; i < declaradores.length; i++) {
                var nome = extrairNomeVariavel(declaradores[i]);
                if (nome) {
                    console.log("[Tabela de Símbolos] Typedef: " + tipo + " " + nome);
                }
            }
            $$ = { type: 'TYPEDEF', typeSpec: $2, declarators: $3 };
        }
    | IDENTIFIER declarator_list ';'
        {
            var tipo = $1;
            var declaradores = $2;
            for (var i = 0; i < declaradores.length; i++) {
                var nome = extrairNomeVariavel(declaradores[i]);
                if (nome) {
                    criarSimbolo(tipo, nome, escopoAtual);
                    console.log("[Tabela de Símbolos] Declaração: " + tipo + " " + nome + " (escopo " + escopoAtual + ")");
                }
            }
            $$ = { type: 'DECLARATION', typeSpec: $1, declarators: $2 };
        }
    ;

declarator_list
    : declarator { $$ = [$1]; }
    | declarator_list ',' declarator { $1.push($3); $$ = $1; }
    ;

declarator
    : pointer IDENTIFIER
        { $$ = { nome: $2, valor: $1 + $2 }; }
    | pointer IDENTIFIER '=' expression
        { $$ = { nome: $2, valor: $1 + $2 }; }
    | pointer IDENTIFIER '=' initializer_list
        { $$ = { nome: $2, valor: $1 + $2 }; }
    | IDENTIFIER
        { $$ = { nome: $1, valor: $1 }; }
    | IDENTIFIER '=' expression
        { $$ = { nome: $1, valor: $1, init: $3 }; }
    | IDENTIFIER '=' initializer_list
        { $$ = { nome: $1, valor: $1 }; }
    | IDENTIFIER array_dimensions
        { $$ = { nome: $1, valor: $1 + $2 }; }
    | IDENTIFIER array_dimensions '=' initializer_list
        { $$ = { nome: $1, valor: $1 + $2 }; }
    ;

array_dimensions
    : '[' ']' { $$ = '[]'; }
    | '[' expression ']' { $$ = '[]'; }
    | array_dimensions '[' expression ']' { $$ = $1 + '[]'; }
    ;

pointer
    : '*' { $$ = '*'; }
    | '*' pointer { $$ = '*' + $2; }
    ;

type_specifier
    : CHAR { $$ = 'char'; }
    | SHORT { $$ = 'short'; }
    | INT { $$ = 'int'; }
    | LONG { $$ = 'long'; }
    | FLOAT { $$ = 'float'; }
    | DOUBLE { $$ = 'double'; }
    | SIGNED { $$ = 'signed'; }
    | UNSIGNED { $$ = 'unsigned'; }
    | VOID { $$ = 'void'; }
    | CONST { $$ = 'const'; }
    | VOLATILE { $$ = 'volatile'; }
    | STRUCT IDENTIFIER '{' declaration_list '}' { $$ = 'struct ' + $2; }
    | STRUCT IDENTIFIER { $$ = 'struct ' + $2; }
    | UNION IDENTIFIER '{' declaration_list '}' { $$ = 'union ' + $2; }
    | UNION IDENTIFIER { $$ = 'union ' + $2; }
    | ENUM IDENTIFIER '{' enum_list '}'
        {
            // Adiciona os enumeradores à tabela de símbolos
            var enumeradores = $4;
            for (var i = 0; i < enumeradores.length; i++) {
                var nomeEnum = enumeradores[i];
                if (typeof nomeEnum === 'string') {
                    criarSimbolo('enum', nomeEnum, escopoAtual);
                    console.log("[Tabela de Símbolos] Enumerador: " + nomeEnum + " (escopo " + escopoAtual + ")");
                }
            }
            $$ = 'enum ' + $2;
        }
    | ENUM IDENTIFIER { $$ = 'enum ' + $2; }
    | SIGNED INT { $$ = 'signed int'; }
    | UNSIGNED INT { $$ = 'unsigned int'; }
    | LONG INT { $$ = 'long int'; }
    | SHORT INT { $$ = 'short int'; }
    | TYPEDEF UNSIGNED LONG IDENTIFIER { $$ = 'typedef unsigned long ' + $4; }
    | TYPEDEF type_specifier { $$ = 'typedef ' + $2; }
    | REGISTER type_specifier { $$ = 'register ' + $2; }
    | CONST type_specifier { $$ = 'const ' + $2; }
    | VOLATILE type_specifier { $$ = 'volatile ' + $2; }
    ;

initializer_list
    : '{' initializer_elements_opt '}'
        { $$ = '{' + $2 + '}'; }
    ;

initializer_elements_opt
    : /* empty */
        { $$ = ''; }
    | initializer_elements
        { $$ = $1; }
    ;

initializer_elements
    : initializer_element
        { $$ = $1; }
    | initializer_elements ',' initializer_element
        { $$ = $1 + ', ' + $3; }
    ;

initializer_element
    : expression
        { $$ = JSON.stringify($1); }
    | initializer_list
        { $$ = $1; }
    ;

declaration_list
    : declaration
        { $$ = [$1]; }
    | declaration_list declaration
        { $1.push($2); $$ = $1; }
    ;

expression_list
    : expression { $$ = [$1]; }
    | expression_list ',' expression { $1.push($3); $$ = $1; }
    ;

enum_list
    : IDENTIFIER
        { $$ = [$1]; }
    | enum_list ',' IDENTIFIER
        { $1.push($3); $$ = $1; }
    ;

function_definition
    : type_specifier IDENTIFIER '(' parameter_list ')' ';'
        { $$ = { type: 'FUNC_DECL', returnType: $1, name: $2, params: $4 }; }
    | type_specifier IDENTIFIER '(' parameter_list ')' save_params enter_function block_statement exit_function
        {
            $$ = { type: 'FUNC_DEF', returnType: $1, name: $2, params: $4, body: $8 };
        }
    ;

save_params
    : /* empty */
        {
            // $0 referencia o símbolo imediatamente anterior (parameter_list)
            parametrosFuncaoAtual = $0;
            $$ = null;
        }
    ;

enter_function
    : /* empty */
        {
            dentroFuncao = true;
            $$ = null;
        }
    ;

exit_function
    : /* empty */
        {
            dentroFuncao = false;
            $$ = null;
        }
    ;

parameter_list
    : /* empty */
        { $$ = []; }
    | parameter_declaration
        { $$ = [$1]; }
    | parameter_list ',' parameter_declaration
        { $1.push($3); $$ = $1; }
    ;

parameter_declaration
    : type_specifier declarator
        { $$ = { type: $1, name: $2 }; }
    | type_specifier
        { $$ = { type: $1 }; }
    ;

block_statement
    : '{' enter_scope statement_list exit_scope '}'
        {
            // Verifica se é um bloco no nível global (fora de função)
            // Só reporta erro uma vez para o primeiro bloco encontrado
            if (!dentroFuncao && escopoAtual === 1 && !blocoGlobalDetectado) {
                blocoGlobalDetectado = true;
                errosSemanticos.push('ERRO SEMÂNTICO: Bloco de código solto não permitido no nível global. O código deve estar dentro de uma função.');
            }
            $$ = { type: 'BLOCK', body: $3 };
        }
    ;

enter_scope
    : /* empty */
        {
            entrarEscopo();

            // Se temos parâmetros salvos, adiciona-os ao escopo (é uma função)
            if (parametrosFuncaoAtual && parametrosFuncaoAtual.length > 0) {
                for (var i = 0; i < parametrosFuncaoAtual.length; i++) {
                    var param = parametrosFuncaoAtual[i];
                    if (param.name) {
                        var nomeParam = extrairNomeVariavel(param.name);
                        if (nomeParam) {
                            criarSimbolo(param.type, nomeParam, escopoAtual);
                            console.log("[Tabela de Símbolos] Parâmetro: " + param.type + " " + nomeParam + " (escopo " + escopoAtual + ")");
                        }
                    }
                }
                parametrosFuncaoAtual = []
            }

            $$ = null;
        }
    ;

exit_scope
    : /* empty */
        {
            sairEscopo();
            $$ = null;
        }
    ;

expression_statement
    : expression ';'
        { $$ = $1; }
    | expression
        { $$ = $1; }
    | ';'
        { $$ = null; }
    ;

selection_statement
    : IF '(' expression ')' statement
        {
            console.log("[Parser] Reconhecido: IF");
            $$ = { type: 'IF', condition: $3, then: $5 };
        }
    | IF '(' expression ')' statement ELSE statement
        {
            console.log("[Parser] Reconhecido: IF-ELSE");
            $$ = { type: 'IF_ELSE', condition: $3, then: $5, else: $7 };
        }
    | SWITCH '(' expression ')' block_statement
        {
            console.log("[Parser] Reconhecido: SWITCH");
            $$ = { type: 'SWITCH', expression: $3, body: $5 };
        }
    ;

labeled_statement
    : CASE expression ':' statement
        {
            console.log("[Parser] Reconhecido: CASE");
            $$ = { type: 'CASE', expression: $2, statement: $4 };
        }
    | DEFAULT ':' statement
        {
            console.log("[Parser] Reconhecido: DEFAULT");
            $$ = { type: 'DEFAULT', statement: $3 };
        }
    ;

iteration_statement
    : WHILE '(' expression ')' statement
        {
            console.log("[Parser] Reconhecido: WHILE");
            $$ = { type: 'WHILE', condition: $3, body: $5 };
        }
    | DO statement WHILE '(' expression ')' ';'
        {
            console.log("[Parser] Reconhecido: DO-WHILE");
            $$ = { type: 'DO_WHILE', body: $2, condition: $5 };
        }
    | FOR '(' enter_scope for_initializer ';' optional_expression ';' optional_expression ')' statement exit_scope
        {
            console.log("[Parser] Reconhecido: FOR");
            $$ = { type: 'FOR', init: $4, condition: $6, increment: $8, body: $10 };
        }
    ;

for_initializer
    : expression
        { $$ = $1; }
    | init_declaration
        {
            var tipo = $1[0];
            var declaradores = $1[1];
            for (var i = 0; i < declaradores.length; i++) {
                var nome = extrairNomeVariavel(declaradores[i]);
                if (nome) {
                    criarSimbolo(tipo, nome, escopoAtual);
                }
            }
            $$ = { type: 'DECL', typeSpec: tipo, declarators: declaradores };
        }
    ;

init_declaration
    : type_specifier declarator_list
        { $$ = [$1, $2]; }
    ;

optional_expression
    : /* empty */
        { $$ = null; }
    | expression
        { $$ = $1; }
    ;

jump_statement
    : RETURN optional_expression ';'
        {
            console.log("[Parser] Reconhecido: return");
            $$ = { type: 'RETURN', value: $2 };
        }
    | BREAK ';'
        {
            console.log("[Parser] Reconhecido: break");
            $$ = { type: 'BREAK' };
        }
    | CONTINUE ';'
        {
            console.log("[Parser] Reconhecido: continue");
            $$ = { type: 'CONTINUE' };
        }
    ;

expression
    : assignment_expression
    | expression '?' expression ':' expression
        { $$ = $1; }
    | expression OR_OP expression
        { $$ = $1; }
    | expression AND_OP expression
        { $$ = $1; }
    | expression EQ_OP expression
        { $$ = $1; }
    | expression NE_OP expression
        { $$ = $1; }
    | expression '<' expression
        { $$ = $1; }
    | expression '>' expression
        { $$ = $1; }
    | expression LE_OP expression
        { $$ = $1; }
    | expression GE_OP expression
        { $$ = $1; }
    | expression '+' expression
        {
            var arvore = criarNo('OP', '+', $1, $3);
            $$ = arvore;
        }
    | expression '-' expression
        {
            var arvore = criarNo('OP', '-', $1, $3);
            $$ = arvore;
        }
    | expression '*' expression
        {
            var arvore = criarNo('OP', '*', $1, $3);
            console.log("[Árvore Sintática] Operação de multiplicação criada");
            $$ = arvore;
        }
    | expression '/' expression
        {
            var arvore = criarNo('OP', '/', $1, $3);
            $$ = arvore;
        }
    | expression '%' expression
        { $$ = $1; }
    | '!' expression %prec UMINUS
        { $$ = $2; }
    | '-' expression %prec UMINUS
        { $$ = $2; }
    | '+' expression %prec UMINUS
        { $$ = $2; }
    | '&' expression %prec UMINUS
        { $$ = $2; }
    | '*' expression %prec UMINUS
        { $$ = $2; }
    | SIZEOF '(' type_name ')'
        { console.log("[Parser] Reconhecido: sizeof"); $$ = 'sizeof'; }
    | SIZEOF expression
        { console.log("[Parser] Reconhecido: sizeof"); $$ = 'sizeof'; }
    | expression ADD_ASSIGN expression
        { $$ = $1; }
    | expression SUB_ASSIGN expression
        { $$ = $1; }
    | expression MUL_ASSIGN expression
        { $$ = $1; }
    | expression DIV_ASSIGN expression
        { $$ = $1; }
    ;

assignment_expression
    : postfix_expression
        { $$ = $1; }
    | postfix_expression '=' expression
        {
            // Atribuição: identifica se é variável simples ou array/membro
            var esq = $1;
            var nomeVar = '';

            // Se for VAR, extrai o nome para análise semântica
            if (esq && esq.tipo === 'VAR') {
                nomeVar = esq.valor;
                var tipoVar = verificarTipoVariavel(nomeVar);
                var tipoExpr = obterTipoExpressao($3);

                if (tipoVar && tipoExpr) {
                    verificarCompatibilidadeTipos(tipoVar, tipoExpr, nomeVar);
                }

                console.log("[Árvore Sintática] Atribuição criada: " + nomeVar + " = ...");
            } else if (esq && esq.tipo === 'MEMBER_ACCESS') {
                // Acesso a membro de struct/union - não verifica tipo pois é complexo
                console.log("[Árvore Sintática] Atribuição a membro de struct/union criada");
            } else {
                console.log("[Árvore Sintática] Atribuição a elemento/membro criada");
            }

            var arvore = criarNo('ATT', '=', esq, $3);
            arvoresSintaticas.push(arvore);
            gerarCodigoIntermediario(arvore);
            $$ = arvore;
        }
    ;

postfix_expression
    : primary
        { $$ = $1; }
    | postfix_expression '[' expression ']'
        { $$ = $1; }
    | IDENTIFIER '(' optional_expression_list ')'
        { console.log("[Parser] Chamada de função: " + $1); $$ = $1; }
    | postfix_expression '.' IDENTIFIER
        {
            // Cria um nó para acesso a membro de struct/union
            $$ = { tipo: 'MEMBER_ACCESS', base: $1, member: $3 };
        }
    | postfix_expression ARROW IDENTIFIER
        {
            // Cria um nó para acesso a membro via ponteiro
            $$ = { tipo: 'MEMBER_ACCESS', base: $1, member: $3 };
        }
    | '(' type_name ')' postfix_expression
        { console.log("[Parser] Type Cast"); $$ = $4; }
    ;

primary
    : IDENTIFIER
        {
            // Verifica se a variável foi declarada no escopo acessível
            var simbolo = buscarSimbolo($1, escopoAtual);
            if (!simbolo) {
                errosSemanticos.push('ERRO SEMÂNTICO: Variável "' + $1 + '" não declarada ou fora do escopo');
            }
            $$ = criarNo('VAR', $1, null, null);
        }
    | INT_NUMBER
        {
            $$ = criarNo('INT', $1, null, null);
        }
    | FLOAT_NUMBER
        {
            $$ = criarNo('FLOAT', $1, null, null);
        }
    | STRING_LITERAL
        { $$ = criarNo('STRING', $1, null, null); }
    | CHAR_LITERAL
        { $$ = criarNo('CHAR', $1, null, null); }
    | '(' expression ')'
        { $$ = $2; }
    | IDENTIFIER INC_OP
        {
            var simbolo = buscarSimbolo($1, escopoAtual);
            if (!simbolo) {
                errosSemanticos.push('ERRO SEMÂNTICO: Variável "' + $1 + '" não declarada ou fora do escopo');
            }
            $$ = criarNo('VAR', $1, null, null);
        }
    | IDENTIFIER DEC_OP
        {
            var simbolo = buscarSimbolo($1, escopoAtual);
            if (!simbolo) {
                errosSemanticos.push('ERRO SEMÂNTICO: Variável "' + $1 + '" não declarada ou fora do escopo');
            }
            $$ = criarNo('VAR', $1, null, null);
        }
    ;

optional_expression_list
    : /* empty */
        { $$ = []; }
    | expression_list
        { $$ = $1; }
    ;

any_number
    : INT_NUMBER
        { $$ = $1; }
    | FLOAT_NUMBER
        { $$ = $1; }
    ;

type_name
    : type_specifier
        { $$ = $1; }
    | type_specifier pointer
        { $$ = $1 + ' ' + $2; }
    ;

%%