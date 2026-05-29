# Loja Online Simples — Flutter + Supabase

Projeto didático para Android Studio usando Flutter, Dart e Supabase.

- Prof. Alexandre Garcez Vieira
- Escola Técnica Estadual Juscelino Kubitschek de Oliveira

## O que foi implementado

- Listagem de produtos carregada da tabela `products` no Supabase.
- Página inicial com acesso a produtos e carrinho.
- Página de produtos com cards, preço, estoque e botão `Selecionar`.
- Página de detalhes com ID, descrição longa e botão `Adicionar ao Carrinho`.
- Carrinho gravado no Supabase nas tabelas `carts` e `cart_items`.
- Controle de quantidade com validação de estoque.
- Cálculo de subtotal, frete, impostos e total.
- Tela de finalização com endereço de cobrança e entrega.
- Criação de pedido nas tabelas `orders` e `order_items`.
- Cancelamento do pedido limpando o carrinho.

## 1. Criar o banco no Supabase

1. Acesse seu projeto no Supabase.
2. Abra **SQL Editor**.
3. Cole o conteúdo do arquivo:

```text
supabase/schema.sql
```

4. Clique em **Run**.
5. Confira se a tabela `products` foi criada com dados iniciais.

## 2. Adicionar o pacote do Supabase ao Flutter

O padrão recomendado para instalar a dependência é:

```bash
flutter pub add supabase_flutter
```

Neste projeto, a dependência já foi incluída no `pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  supabase_flutter: ^2.0.0
```

Depois execute:

```bash
flutter pub get
```

## 3. Configurar URL e anon key

No Supabase, copie:

- Project URL
- anon/public key

Depois execute o app usando `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=SUA_ANON_KEY
```

Outra opção é editar diretamente as constantes no início do arquivo `lib/main.dart`:

```dart
const String supabaseUrl = 'https://SEU-PROJETO.supabase.co';
const String supabaseAnonKey = 'SUA_ANON_KEY';
```

## 4. Abrir no Android Studio

1. Abra o Android Studio.
2. Selecione **Open**.
3. Escolha a pasta do projeto.
4. Aguarde o carregamento do Flutter.
5. Execute `flutter pub get`.
6. Selecione um emulador Android ou aparelho físico.
7. Execute o projeto.

## Observação de segurança

As políticas RLS deste exemplo foram configuradas para uso didático com `anon key`, sem login obrigatório. Em um sistema real de produção, recomenda-se usar Supabase Auth e substituir as políticas públicas por políticas baseadas em `auth.uid()`.
