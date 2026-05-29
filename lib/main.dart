import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// =============================================================
/// Loja Online Simples - Flutter + Supabase
/// =============================================================
/// Antes de executar:
/// 1) Rode o arquivo supabase/schema.sql no SQL Editor do Supabase.
/// 2) No terminal do projeto, execute:
///    flutter pub add supabase_flutter
/// 3) Configure a URL e a anon key do seu projeto abaixo ou use --dart-define:
///    flutter run \
///      --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
///      --dart-define=SUPABASE_ANON_KEY=SUA_ANON_KEY
/// =============================================================

const String supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://vebhmmkocjnwypdxupzd.supabase.co',
);

const String supabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'sb_publishable_lq6XVEO2fFb4uldYnLyn7w_Wl_RRG3z',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );

  runApp(const LojaOnlineApp());
}

final SupabaseClient supabase = Supabase.instance.client;

class Product {
  final String id;
  final String name;
  final double price;
  final int stock;
  final String icon;
  final String shortDescription;
  final String longDescription;

  const Product({
    required this.id,
    required this.name,
    required this.price,
    required this.stock,
    required this.icon,
    required this.shortDescription,
    required this.longDescription,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as String,
      name: map['name'] as String,
      price: (map['price'] as num).toDouble(),
      stock: map['stock'] as int,
      icon: map['icon'] as String? ?? 'shopping_bag',
      shortDescription: map['short_description'] as String,
      longDescription: map['long_description'] as String,
    );
  }
}

class CartItem {
  final Product product;
  final int quantity;

  const CartItem({required this.product, required this.quantity});

  double get subtotal => product.price * quantity;
}

class CheckoutData {
  String customerName = 'João da Silva';
  String customerEmail = 'joao.silva@email.com';
  String billingAddress = 'Rua das Flores, 123';
  String billingCity = 'São Paulo';
  String billingState = 'SP';
  String billingZip = '01234-567';
  bool sameAddress = true;
  String shippingAddress = 'Rua das Flores, 123';
  String shippingCity = 'São Paulo';
  String shippingState = 'SP';
  String shippingZip = '01234-567';
}

/// Camada de acesso ao Supabase.
/// Ela concentra as operações de banco para as telas ficarem mais simples.
class StoreRepository {
  StoreRepository({required this.sessionId});

  final String sessionId;
  String? _cartId;

  Future<List<Product>> fetchProducts() async {
    final List<dynamic> response = await supabase
        .from('products')
        .select()
        .eq('is_active', true)
        .order('name');

    return response
        .map((dynamic row) => Product.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  Future<String> ensureCart() async {
    if (_cartId != null) return _cartId!;

    final Map<String, dynamic>? existing = await supabase
        .from('carts')
        .select('id')
        .eq('session_id', sessionId)
        .maybeSingle();

    if (existing != null) {
      _cartId = existing['id'] as String;
      return _cartId!;
    }

    final Map<String, dynamic> inserted = await supabase
        .from('carts')
        .insert({'session_id': sessionId})
        .select('id')
        .single();

    _cartId = inserted['id'] as String;
    return _cartId!;
  }

  Future<List<CartItem>> fetchCartItems() async {
    final String cartId = await ensureCart();

    final List<dynamic> response = await supabase
        .from('cart_items')
        .select('quantity, products(*)')
        .eq('cart_id', cartId)
        .order('created_at');

    return response.map((dynamic row) {
      final Map<String, dynamic> item = row as Map<String, dynamic>;
      final Product product = Product.fromMap(
        item['products'] as Map<String, dynamic>,
      );
      return CartItem(
        product: product,
        quantity: item['quantity'] as int,
      );
    }).toList();
  }

  Future<int> quantityOf(String productId) async {
    final String cartId = await ensureCart();
    final Map<String, dynamic>? row = await supabase
        .from('cart_items')
        .select('quantity')
        .eq('cart_id', cartId)
        .eq('product_id', productId)
        .maybeSingle();
    return row == null ? 0 : row['quantity'] as int;
  }

  Future<void> setQuantity(Product product, int quantity) async {
    final String cartId = await ensureCart();

    if (quantity <= 0) {
      await supabase
          .from('cart_items')
          .delete()
          .eq('cart_id', cartId)
          .eq('product_id', product.id);
      return;
    }

    await supabase.from('cart_items').upsert(
      {
        'cart_id': cartId,
        'product_id': product.id,
        'quantity': quantity,
      },
      onConflict: 'cart_id,product_id',
    );
  }

  Future<void> clearCart() async {
    final String cartId = await ensureCart();
    await supabase.from('cart_items').delete().eq('cart_id', cartId);
  }

  Future<String> createOrder({
    required CheckoutData checkout,
    required List<CartItem> items,
    required double subtotal,
    required double shipping,
    required double taxes,
    required double total,
  }) async {
    final String confirmation = _generateConfirmationNumber();

    final Map<String, dynamic> order = await supabase
        .from('orders')
        .insert({
          'confirmation_number': confirmation,
          'session_id': sessionId,
          'customer_name': checkout.customerName,
          'customer_email': checkout.customerEmail,
          'billing_address': checkout.billingAddress,
          'billing_city': checkout.billingCity,
          'billing_state': checkout.billingState,
          'billing_zip': checkout.billingZip,
          'shipping_address': checkout.sameAddress
              ? checkout.billingAddress
              : checkout.shippingAddress,
          'shipping_city': checkout.sameAddress
              ? checkout.billingCity
              : checkout.shippingCity,
          'shipping_state': checkout.sameAddress
              ? checkout.billingState
              : checkout.shippingState,
          'shipping_zip': checkout.sameAddress
              ? checkout.billingZip
              : checkout.shippingZip,
          'subtotal': subtotal,
          'shipping': shipping,
          'taxes': taxes,
          'total': total,
          'status': 'confirmed',
        })
        .select('id')
        .single();

    final String orderId = order['id'] as String;
    final List<Map<String, dynamic>> orderItems = items.map((CartItem item) {
      return {
        'order_id': orderId,
        'product_id': item.product.id,
        'product_name': item.product.name,
        'unit_price': item.product.price,
        'quantity': item.quantity,
        'subtotal': item.subtotal,
      };
    }).toList();

    await supabase.from('order_items').insert(orderItems);
    await clearCart();

    return confirmation;
  }

  String _generateConfirmationNumber() {
    final int randomNumber = 100000 + Random().nextInt(900000);
    return '#$randomNumber';
  }
}

class StoreController extends ChangeNotifier {
  StoreController() {
    sessionId = 'sessao-${DateTime.now().millisecondsSinceEpoch}';
    repository = StoreRepository(sessionId: sessionId);
  }

  late final String sessionId;
  late final StoreRepository repository;

  List<Product> products = <Product>[];
  List<CartItem> cartItems = <CartItem>[];
  bool loading = true;
  bool busy = false;
  String? error;
  String? confirmationNumber;

  Future<void> start() async {
    try {
      loading = true;
      notifyListeners();
      products = await repository.fetchProducts();
      cartItems = await repository.fetchCartItems();
      loading = false;
      notifyListeners();
    } catch (e) {
      loading = false;
      error = 'Falha ao conectar ao Supabase: $e';
      notifyListeners();
    }
  }

  Future<void> refreshCart() async {
    cartItems = await repository.fetchCartItems();
    notifyListeners();
  }

  int quantityOf(Product product) {
    for (final CartItem item in cartItems) {
      if (item.product.id == product.id) return item.quantity;
    }
    return 0;
  }

  Future<bool> addToCart(Product product) async {
    return updateQuantity(product, quantityOf(product) + 1);
  }

  Future<bool> updateQuantity(Product product, int quantity) async {
    if (quantity > product.stock) return false;
    try {
      busy = true;
      notifyListeners();
      await repository.setQuantity(product, quantity);
      confirmationNumber = null;
      await refreshCart();
      busy = false;
      notifyListeners();
      return true;
    } catch (e) {
      busy = false;
      error = 'Erro ao atualizar o carrinho: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> cancelOrder() async {
    busy = true;
    notifyListeners();
    await repository.clearCart();
    confirmationNumber = null;
    await refreshCart();
    busy = false;
    notifyListeners();
  }

  Future<String> finishOrder(CheckoutData checkout) async {
    if (cartItems.isEmpty) {
      throw Exception('O carrinho está vazio.');
    }

    busy = true;
    notifyListeners();
    final String number = await repository.createOrder(
      checkout: checkout,
      items: List<CartItem>.from(cartItems),
      subtotal: subtotal,
      shipping: shipping,
      taxes: taxes,
      total: total,
    );
    confirmationNumber = number;
    await refreshCart();
    busy = false;
    notifyListeners();
    return number;
  }

  int get cartItemCount => cartItems.fold(0, (int total, CartItem item) {
        return total + item.quantity;
      });

  double get subtotal => cartItems.fold(0, (double total, CartItem item) {
        return total + item.subtotal;
      });

  double get shipping => subtotal == 0 ? 0 : (subtotal >= 300 ? 0 : 29.90);
  double get taxes => subtotal * 0.10;
  double get total => subtotal + shipping + taxes;
}

class LojaOnlineApp extends StatefulWidget {
  const LojaOnlineApp({super.key});

  @override
  State<LojaOnlineApp> createState() => _LojaOnlineAppState();
}

class _LojaOnlineAppState extends State<LojaOnlineApp> {
  final StoreController controller = StoreController();

  @override
  void initState() {
    super.initState();
    controller.start();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Loja Online Simples',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        scaffoldBackgroundColor: const Color(0xFFF7F9FC),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
      ),
      home: AnimatedBuilder(
        animation: controller,
        builder: (BuildContext context, Widget? child) {
          if (controller.loading) return const LoadingPage();
          if (controller.error != null) {
            return ErrorPage(
              message: controller.error!,
              onRetry: controller.start,
            );
          }
          return HomePage(controller: controller);
        },
      ),
    );
  }
}

class AppColors {
  static const Color primary = Color(0xFF075EDB);
  static const Color primaryDark = Color(0xFF0A2E66);
  static const Color success = Color(0xFF2EAD55);
  static const Color danger = Color(0xFFE53935);
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

class ErrorPage extends StatelessWidget {
  const ErrorPage({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Loja Online Simples')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.cloud_off, color: AppColors.danger, size: 72),
            const SizedBox(height: 16),
            const Text(
              'Não foi possível carregar os dados do Supabase.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({required this.controller, super.key});

  final StoreController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: StoreAppBar(controller: controller, title: 'Loja Online Simples'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          Container(
            height: 170,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFFDDF0FF), Color(0xFFFFFFFF)],
              ),
              border: Border.all(color: const Color(0xFFE0E7FF)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.headphones, size: 72, color: AppColors.primaryDark),
                SizedBox(width: 20),
                Icon(Icons.watch, size: 64, color: Colors.black87),
                SizedBox(width: 20),
                Icon(Icons.speaker, size: 70, color: Colors.grey),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Bem-vindo à Loja Online Simples!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.primaryDark,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Aqui você encontra produtos de qualidade com preços justos, estoque controlado pelo Supabase e finalização de pedido.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ProductsPage(controller: controller),
              ),
            ),
            icon: const Icon(Icons.shopping_bag_outlined),
            label: const Text('Ver Produtos'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openCart(context, controller),
            icon: const Icon(Icons.shopping_cart_outlined),
            label: const Text('Carrinho'),
          ),
          const SizedBox(height: 24),
          InfoBox(
            icon: Icons.storage,
            title: 'Integração com Supabase',
            text:
                'Os produtos e o carrinho são lidos e gravados no banco PostgreSQL do Supabase.',
          ),
        ],
      ),
    );
  }
}

class ProductsPage extends StatelessWidget {
  const ProductsPage({required this.controller, super.key});

  final StoreController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: StoreAppBar(controller: controller, title: 'Produtos'),
          body: RefreshIndicator(
            onRefresh: controller.start,
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: controller.products.length,
              itemBuilder: (BuildContext context, int index) {
                final Product product = controller.products[index];
                return ProductCard(
                  product: product,
                  onSelect: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ProductDetailsPage(
                        controller: controller,
                        product: product,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard({required this.product, required this.onSelect, super.key});

  final Product product;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            ProductIcon(icon: product.icon, size: 62),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(product.shortDescription),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  money(product.price),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text('Estoque: ${product.stock}'),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: onSelect,
                  child: const Text('Selecionar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ProductDetailsPage extends StatelessWidget {
  const ProductDetailsPage({
    required this.controller,
    required this.product,
    super.key,
  });

  final StoreController controller;
  final Product product;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: StoreAppBar(controller: controller, title: 'Detalhes'),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ProductIcon(icon: product.icon, size: 120),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          product.name,
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('ID: ${product.id}'),
                        const SizedBox(height: 8),
                        Text(product.shortDescription),
                        const SizedBox(height: 12),
                        Text(
                          money(product.price),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 24,
                          ),
                        ),
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.check_circle,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 6),
                            Text('Em estoque: ${product.stock}'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 32),
              const Text(
                'Descrição',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(product.longDescription, style: const TextStyle(height: 1.4)),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: controller.busy
                    ? null
                    : () async {
                        final bool ok = await controller.addToCart(product);
                        if (!context.mounted) return;
                        showMessage(
                          context,
                          ok
                              ? 'Produto adicionado ao carrinho com sucesso!'
                              : 'Quantidade solicitada excede o estoque.',
                          success: ok,
                        );
                      },
                icon: const Icon(Icons.shopping_cart_outlined),
                label: const Text('Adicionar ao Carrinho'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Ver Mais Produtos'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CartPage extends StatelessWidget {
  const CartPage({required this.controller, super.key});

  final StoreController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: StoreAppBar(controller: controller, title: 'Carrinho'),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(
                'Carrinho de Compras (${controller.cartItemCount} itens)',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (controller.cartItems.isEmpty)
                const InfoBox(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Carrinho vazio',
                  text: 'Toque em Ver Mais Produtos para adicionar itens.',
                ),
              for (final CartItem item in controller.cartItems)
                CartItemCard(controller: controller, item: item),
              const SizedBox(height: 12),
              SummaryCard(controller: controller),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: controller.cartItems.isEmpty
                    ? null
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => CheckoutPage(controller: controller),
                          ),
                        ),
                icon: const Icon(Icons.lock_outline),
                label: const Text('Finalizar Pedido'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: controller.cartItems.isEmpty
                    ? null
                    : () async {
                        await controller.cancelOrder();
                        if (!context.mounted) return;
                        showMessage(
                          context,
                          'Pedido cancelado. Carrinho zerado.',
                          success: false,
                        );
                      },
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                label: const Text('Cancelar Pedido'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProductsPage(controller: controller),
                  ),
                ),
                icon: const Icon(Icons.shopping_cart_outlined),
                label: const Text('Ver Mais Produtos'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CartItemCard extends StatelessWidget {
  const CartItemCard({required this.controller, required this.item, super.key});

  final StoreController controller;
  final CartItem item;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            ProductIcon(icon: item.product.icon, size: 58),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('ID: ${item.product.id}'),
                  Text(
                    item.product.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(money(item.product.price)),
                  QuantityControl(
                    quantity: item.quantity,
                    onMinus: () => controller.updateQuantity(
                      item.product,
                      item.quantity - 1,
                    ),
                    onPlus: () async {
                      final bool ok = await controller.updateQuantity(
                        item.product,
                        item.quantity + 1,
                      );
                      if (!ok && context.mounted) {
                        showMessage(
                          context,
                          'Quantidade solicitada excede o estoque. Estoque disponível: ${item.product.stock}.',
                          success: false,
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                const Text('Subtotal'),
                Text(
                  money(item.subtotal),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({required this.controller, super.key});

  final StoreController controller;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  final CheckoutData checkout = CheckoutData();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: StoreAppBar(
            controller: widget.controller,
            title: 'Finalização',
          ),
          body: Form(
            key: formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                const Text(
                  'Endereço de cobrança',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                Field(
                  label: 'Nome',
                  initialValue: checkout.customerName,
                  onSaved: (String value) => checkout.customerName = value,
                ),
                Field(
                  label: 'E-mail',
                  initialValue: checkout.customerEmail,
                  onSaved: (String value) => checkout.customerEmail = value,
                ),
                Field(
                  label: 'Endereço',
                  initialValue: checkout.billingAddress,
                  onSaved: (String value) => checkout.billingAddress = value,
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Field(
                        label: 'Cidade',
                        initialValue: checkout.billingCity,
                        onSaved: (String value) => checkout.billingCity = value,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 90,
                      child: Field(
                        label: 'UF',
                        initialValue: checkout.billingState,
                        onSaved: (String value) => checkout.billingState = value,
                      ),
                    ),
                  ],
                ),
                Field(
                  label: 'CEP',
                  initialValue: checkout.billingZip,
                  onSaved: (String value) => checkout.billingZip = value,
                ),
                CheckboxListTile(
                  value: checkout.sameAddress,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Usar o mesmo endereço de cobrança'),
                  onChanged: (bool? value) {
                    setState(() => checkout.sameAddress = value ?? true);
                  },
                ),
                if (!checkout.sameAddress) ...<Widget>[
                  const Text(
                    'Endereço de entrega',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  Field(
                    label: 'Endereço de entrega',
                    initialValue: checkout.shippingAddress,
                    onSaved: (String value) => checkout.shippingAddress = value,
                  ),
                  Field(
                    label: 'Cidade de entrega',
                    initialValue: checkout.shippingCity,
                    onSaved: (String value) => checkout.shippingCity = value,
                  ),
                  Field(
                    label: 'UF de entrega',
                    initialValue: checkout.shippingState,
                    onSaved: (String value) => checkout.shippingState = value,
                  ),
                  Field(
                    label: 'CEP de entrega',
                    initialValue: checkout.shippingZip,
                    onSaved: (String value) => checkout.shippingZip = value,
                  ),
                ],
                const SizedBox(height: 12),
                SummaryCard(controller: widget.controller),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: widget.controller.busy
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          formKey.currentState!.save();
                          try {
                            final String number = await widget.controller
                                .finishOrder(checkout);
                            if (!context.mounted) return;
                            showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                icon: const Icon(
                                  Icons.check_circle,
                                  color: AppColors.success,
                                  size: 48,
                                ),
                                title: const Text('Pedido confirmado'),
                                content: Text(
                                  'Número de confirmação: $number\n\nOs dados foram gravados no Supabase.',
                                ),
                                actions: <Widget>[
                                  TextButton(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      Navigator.pop(context);
                                    },
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            showMessage(context, e.toString(), success: false);
                          }
                        },
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Confirmar Pedido'),
                ),
                if (widget.controller.confirmationNumber != null) ...<Widget>[
                  const SizedBox(height: 12),
                  InfoBox(
                    icon: Icons.check_circle,
                    title:
                        'Pedido confirmado: ${widget.controller.confirmationNumber}',
                    text: 'Registro criado nas tabelas orders e order_items.',
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class StoreAppBar extends StatelessWidget implements PreferredSizeWidget {
  const StoreAppBar({required this.controller, required this.title, super.key});

  final StoreController controller;
  final String title;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(title),
      actions: <Widget>[
        Stack(
          alignment: Alignment.center,
          children: <Widget>[
            IconButton(
              onPressed: () => openCart(context, controller),
              icon: const Icon(Icons.shopping_cart_outlined),
            ),
            if (controller.cartItemCount > 0)
              Positioned(
                right: 6,
                top: 6,
                child: CircleAvatar(
                  radius: 9,
                  backgroundColor: AppColors.danger,
                  child: Text(
                    '${controller.cartItemCount}',
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class ProductIcon extends StatelessWidget {
  const ProductIcon({required this.icon, required this.size, super.key});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Icon(iconData(icon), size: size * 0.55, color: AppColors.primary),
    );
  }
}

class QuantityControl extends StatelessWidget {
  const QuantityControl({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
    super.key,
  });

  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton.outlined(
          onPressed: onMinus,
          icon: const Icon(Icons.remove),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text('$quantity', style: const TextStyle(fontSize: 18)),
        ),
        IconButton.outlined(
          onPressed: onPlus,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

class SummaryCard extends StatelessWidget {
  const SummaryCard({required this.controller, super.key});

  final StoreController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            totalLine('Subtotal', controller.subtotal),
            totalLine('Frete', controller.shipping),
            totalLine('Impostos (10%)', controller.taxes),
            const Divider(),
            totalLine('Total', controller.total, highlight: true),
          ],
        ),
      ),
    );
  }
}

Widget totalLine(String label, double value, {bool highlight = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(fontWeight: highlight ? FontWeight.bold : null),
        ),
        Text(
          money(value),
          style: TextStyle(
            color: highlight ? AppColors.primary : null,
            fontWeight: highlight ? FontWeight.bold : null,
            fontSize: highlight ? 18 : null,
          ),
        ),
      ],
    ),
  );
}

class InfoBox extends StatelessWidget {
  const InfoBox({
    required this.icon,
    required this.title,
    required this.text,
    super.key,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBD3FF)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: AppColors.primary, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(text),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field({
    required this.label,
    required this.initialValue,
    required this.onSaved,
    super.key,
  });

  final String label;
  final String initialValue;
  final ValueChanged<String> onSaved;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        initialValue: initialValue,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        validator: (String? value) {
          if (value == null || value.trim().isEmpty) {
            return 'Campo obrigatório';
          }
          return null;
        },
        onSaved: (String? value) => onSaved(value!.trim()),
      ),
    );
  }
}

void openCart(BuildContext context, StoreController controller) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => CartPage(controller: controller)),
  );
}

void showMessage(BuildContext context, String message, {required bool success}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: success ? AppColors.success : AppColors.danger,
    ),
  );
}

IconData iconData(String name) {
  switch (name) {
    case 'headphones':
      return Icons.headphones;
    case 'watch':
      return Icons.watch;
    case 'speaker':
      return Icons.speaker;
    case 'mouse':
      return Icons.mouse;
    case 'keyboard':
      return Icons.keyboard;
    default:
      return Icons.shopping_bag_outlined;
  }
}

String money(double value) {
  return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
}
